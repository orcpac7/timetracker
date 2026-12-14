/**
 * Exports every row of the app's tables to a JSON document and imports such a
 * document back, replacing all existing data.
 */
component extends="Model" {

	variables.FORMAT_NAME = "timekeeper-export";
	variables.FORMAT_VERSION = 1;
	variables.TABLES = ["projectCodes", "tasks", "timeEntries"];
	variables.NULL_MARKER = "n";
	variables.VALUE_PREFIX = "v";

	function config() {
		table(false);
	}

	/**
	 * Read every row of every table, including soft-deleted rows and running timers.
	 * @return Struct with format, formatVersion, exportedAt and tables.{name}.{columns, rows}.
	 */
	public struct function exportData() {
		local.payload = [:];
		local.payload["format"] = variables.FORMAT_NAME;
		local.payload["formatVersion"] = variables.FORMAT_VERSION;
		local.payload["exportedAt"] = DateTimeFormat(Now(), "yyyy-mm-dd'T'HH:nn:ss");
		local.payload["tables"] = [:];
		for (local.tableName in variables.TABLES) {
			local.payload["tables"][local.tableName] = exportTable(local.tableName);
		}
		return local.payload;
	}

	/**
	 * Serialize exportData() as JSON.
	 * @return JSON document.
	 */
	public string function exportJson() {
		return SerializeJSON(exportData());
	}

	/**
	 * Replace all data with the contents of an export document. Validates the
	 * whole document and writes a backup of the current data before changing anything.
	 * @json Export document produced by exportJson().
	 * @backupDirectory Folder for the pre-import backup file.
	 * @return Struct with row counts per table, backupPath, and missingReferences: how many
	 *         rows point to a project code or task that is not in the file (imported as-is).
	 * @throws DataTransfer.InvalidFile when the document is unusable; existing data is left unchanged.
	 */
	public struct function importJson(required string json, string backupDirectory = defaultBackupDirectory()) {
		local.payload = parsePayload(arguments.json);
		local.missingReferences = validatePayload(local.payload);

		local.result = [:];
		local.result["missingReferences"] = local.missingReferences;
		local.result["backupPath"] = writeBackup(arguments.backupDirectory);

		transaction {
			try {
				for (local.i = ArrayLen(variables.TABLES); local.i >= 1; local.i--) {
					runSql("DELETE FROM ""#variables.TABLES[local.i]#""");
				}
				for (local.tableName in variables.TABLES) {
					local.result[local.tableName] = insertRows(local.tableName, local.payload.tables[local.tableName]);
				}
			} catch (any e) {
				transaction action="rollback";
				Throw(type = "DataTransfer.InvalidFile", message = "The file could not be imported: #e.message# #e.detail#");
			}
			transaction action="commit";
		}
		return local.result;
	}

	/**
	 * Write the current data as an export document.
	 * @directory Folder to write into; created when missing.
	 * @return Full path of the backup file.
	 */
	public string function writeBackup(string directory = defaultBackupDirectory()) {
		local.directory = unmappedPath(arguments.directory);
		if (!DirectoryExists(local.directory)) {
			DirectoryCreate(local.directory);
		}
		local.path = arguments.directory & "/timekeeper-backup-" & DateTimeFormat(Now(), "yyyymmdd-HHnnss-lll") & ".json";
		try {
			FileWrite(unmappedPath(local.path), exportJson(), "utf-8");
		} catch (any e) {
			Throw(type = "DataTransfer.BackupFailed", message = "Could not write the backup file #local.path#: #e.message#");
		}
		return local.path;
	}

	/**
	 * Default backup folder: a backups folder beside the active SQLite database file.
	 * @return Absolute folder path.
	 */
	public string function defaultBackupDirectory() {
		local.datasources = GetApplicationSettings().datasources ?: {};
		local.connection = local.datasources[get("dataSourceName")].connectionString ?: "";
		if (!ReFindNoCase("^jdbc:sqlite:", local.connection)) {
			Throw(type = "DataTransfer.NoBackupFolder", message = "Cannot find the SQLite file for datasource #get('dataSourceName')# to place backups beside it.");
		}
		local.databaseFile = Replace(ReReplaceNoCase(local.connection, "^jdbc:sqlite:", ""), "\", "/", "all");
		return GetDirectoryFromPath(local.databaseFile) & "backups";
	}

	private string function unmappedPath(required string path) {
		return Left(arguments.path, 1) == "/" ? "file://" & arguments.path : arguments.path;
	}

	private struct function exportTable(required string tableName) {
		local.columns = tableColumns(arguments.tableName);
		local.selects = [];
		for (local.column in local.columns) {
			ArrayAppend(local.selects, "IFNULL('#variables.VALUE_PREFIX#' || CAST(""#local.column#"" AS TEXT), '#variables.NULL_MARKER#') AS ""#local.column#""");
		}
		local.sql = "
			SELECT #ArrayToList(local.selects, ", ")#
			FROM ""#arguments.tableName#""
			ORDER BY id
		";
		local.query = runSql(local.sql);

		local.rows = [];
		for (local.r = 1; local.r <= local.query.recordCount; local.r++) {
			local.row = [:];
			for (local.column in local.columns) {
				local.raw = local.query[local.column][local.r];
				if (local.raw != variables.NULL_MARKER) {
					local.row[local.column] = Mid(local.raw, 2, Len(local.raw));
				}
			}
			ArrayAppend(local.rows, local.row);
		}

		local.table = [:];
		local.table["columns"] = local.columns;
		local.table["rows"] = local.rows;
		return local.table;
	}

	private numeric function insertRows(required string tableName, required struct tableData) {
		local.columns = arguments.tableData.columns;
		local.placeholders = [];
		local.quoted = [];
		for (local.c = 1; local.c <= ArrayLen(local.columns); local.c++) {
			ArrayAppend(local.quoted, """#local.columns[local.c]#""");
			ArrayAppend(local.placeholders, ":c#local.c#");
		}
		local.sql = "
			INSERT INTO ""#arguments.tableName#"" (#ArrayToList(local.quoted, ", ")#)
			VALUES (#ArrayToList(local.placeholders, ", ")#)
		";
		for (local.row in arguments.tableData.rows) {
			local.params = {};
			for (local.c = 1; local.c <= ArrayLen(local.columns); local.c++) {
				local.has = StructKeyExists(local.row, local.columns[local.c]);
				local.params["c#local.c#"] = {
					value = local.has ? ToString(local.row[local.columns[local.c]]) : "",
					cfsqltype = "cf_sql_varchar",
					null = !local.has
				};
			}
			runSql(local.sql, local.params);
		}
		return ArrayLen(arguments.tableData.rows);
	}

	private struct function parsePayload(required string json) {
		if (!IsJSON(arguments.json)) {
			failImport("The file is not valid JSON.");
		}
		local.payload = DeserializeJSON(arguments.json);
		if (!IsStruct(local.payload)) {
			failImport("The file is not a Timekeeper export.");
		}
		return local.payload;
	}

	private numeric function validatePayload(required struct payload) {
		if ((arguments.payload.format ?: "") != variables.FORMAT_NAME) {
			failImport("The file is not a Timekeeper export.");
		}
		local.version = arguments.payload.formatVersion ?: "";
		if (!IsNumeric(local.version) || local.version < 1) {
			failImport("The file has no valid formatVersion.");
		}
		if (local.version > variables.FORMAT_VERSION) {
			failImport("The file was made by a newer version of Timekeeper (format #local.version#; this app reads up to #variables.FORMAT_VERSION#).");
		}
		if (!IsStruct(arguments.payload.tables ?: "")) {
			failImport("The file has no tables.");
		}
		for (local.tableName in arguments.payload.tables) {
			if (!ArrayFindNoCase(variables.TABLES, local.tableName)) {
				failImport("The file contains an unknown table: #local.tableName#.");
			}
		}

		local.ids = {};
		for (local.tableName in variables.TABLES) {
			if (!StructKeyExists(arguments.payload.tables, local.tableName)) {
				failImport("The file is missing the #local.tableName# table.");
			}
			local.ids[local.tableName] = validateTable(local.tableName, arguments.payload.tables[local.tableName]);
		}

		return countMissingReferences("tasks", arguments.payload.tables.tasks.rows, "projectCode_id", local.ids.projectCodes, false)
			+ countMissingReferences("timeEntries", arguments.payload.tables.timeEntries.rows, "projectCode_id", local.ids.projectCodes, false)
			+ countMissingReferences("timeEntries", arguments.payload.tables.timeEntries.rows, "task_id", local.ids.tasks, true);
	}

	private struct function validateTable(required string tableName, required any tableData) {
		if (!IsStruct(arguments.tableData) || !IsArray(arguments.tableData.columns ?: "") || !IsArray(arguments.tableData.rows ?: "")) {
			failImport("The #arguments.tableName# table must have columns and rows lists.");
		}
		local.known = tableColumns(arguments.tableName);
		local.fileColumns = {};
		for (local.column in arguments.tableData.columns) {
			if (!IsSimpleValue(local.column) || !ArrayFindNoCase(local.known, local.column)) {
				failImport("The #arguments.tableName# table has an unknown column: #IsSimpleValue(local.column) ? local.column : '(not text)'#.");
			}
			local.fileColumns[local.column] = true;
		}
		if (!StructKeyExists(local.fileColumns, "id")) {
			failImport("The #arguments.tableName# table must include the id column.");
		}

		local.ids = {};
		for (local.row in arguments.tableData.rows) {
			if (!IsStruct(local.row)) {
				failImport("The #arguments.tableName# table has a row that is not an object.");
			}
			for (local.key in local.row) {
				if (!StructKeyExists(local.fileColumns, local.key)) {
					failImport("A #arguments.tableName# row has a value for a column not listed in its columns: #local.key#.");
				}
				if (StructKeyExists(local.row, local.key) && !IsSimpleValue(local.row[local.key])) {
					failImport("A #arguments.tableName# row has a non-text value in #local.key#.");
				}
			}
			local.id = local.row.id ?: "";
			if (!Len(local.id)) {
				failImport("A #arguments.tableName# row has no id.");
			}
			local.ids[local.id] = true;
		}
		return local.ids;
	}

	private numeric function countMissingReferences(
		required string tableName,
		required array rows,
		required string column,
		required struct parentIds,
		required boolean allowNull
	) {
		local.missing = 0;
		for (local.row in arguments.rows) {
			local.value = local.row[arguments.column] ?: "";
			if (!Len(local.value)) {
				if (!arguments.allowNull) {
					failImport("#arguments.tableName# row #local.row.id# has no #arguments.column#.");
				}
				continue;
			}
			if (!StructKeyExists(arguments.parentIds, local.value)) {
				local.missing++;
			}
		}
		return local.missing;
	}

	private array function tableColumns(required string tableName) {
		local.info = runSql("PRAGMA table_info(""#arguments.tableName#"")");
		local.columns = [];
		for (local.r = 1; local.r <= local.info.recordCount; local.r++) {
			ArrayAppend(local.columns, local.info.name[local.r]);
		}
		return local.columns;
	}

	private any function runSql(required string sql, struct params = {}) {
		return QueryExecute(arguments.sql, arguments.params, {datasource = get("dataSourceName")});
	}

	private void function failImport(required string message) {
		Throw(type = "DataTransfer.InvalidFile", message = arguments.message);
	}

}
