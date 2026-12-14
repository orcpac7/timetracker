component extends="wheels.WheelsTest" {

	function beforeAll() {
		if (!ReFindNoCase("_test$", get("dataSourceName"))) {
			Throw(type = "DataTransferSpec.WrongDatabase", message = "DataTransferSpec replaces all data; run it with useTestDB=true.");
		}
		variables.transfer = model("DataTransfer");
		variables.backupDir = GetTempDirectory() & "tk-transfer-spec-" & CreateUUID();
	}

	function afterAll() {
		if (DirectoryExists(variables.backupDir)) {
			DirectoryDelete(variables.backupDir, true);
		}
	}

	function run() {
		describe("DataTransfer export and import", function() {

			beforeEach(function() {
				seed();
			});

			it("round-trips every row, value and storage type exactly", function() {
				local.before = snapshot();
				local.json = variables.transfer.exportJson();
				model("ProjectCode").create(code = 9299, description = "Added after export", active = 1);
				model("TimeEntry").deleteAll(softDelete = false);

				variables.transfer.importJson(local.json, variables.backupDir);

				expect(snapshot()).toBe(local.before);
			});

			it("replaces rows that are not in the file", function() {
				local.json = variables.transfer.exportJson();
				model("ProjectCode").create(code = 9299, description = "Added after export", active = 1);

				variables.transfer.importJson(local.json, variables.backupDir);

				expect(model("ProjectCode").count(where = "code = 9299", includeSoftDeletes = true)).toBe(0);
			});

			it("keeps NULL and empty values distinct, and keeps soft-deleted rows", function() {
				variables.transfer.importJson(variables.transfer.exportJson(), variables.backupDir);

				local.running = rawQuery("SELECT COUNT(*) AS n FROM timeEntries WHERE id = #variables.runningId# AND endedAt IS NULL");
				local.emptyNotes = rawQuery("SELECT COUNT(*) AS n FROM timeEntries WHERE id = #variables.adhocId# AND notes = ''");
				local.softDeleted = rawQuery("SELECT COUNT(*) AS n FROM projectCodes WHERE id = #variables.deletedCodeId# AND deletedAt IS NOT NULL");
				expect(local.running.n).toBe(1, "Running entry keeps a NULL endedAt");
				expect(local.emptyNotes.n).toBe(1, "Ad-hoc entry keeps empty notes");
				expect(local.softDeleted.n).toBe(1, "Soft-deleted code keeps deletedAt");
			});

			it("returns row counts and writes a backup of the data it replaced", function() {
				local.before = DeserializeJSON(variables.transfer.exportJson()).tables;
				local.json = variables.transfer.exportJson();
				model("ProjectCode").create(code = 9299, description = "Added after export", active = 1);
				local.replaced = DeserializeJSON(variables.transfer.exportJson()).tables;

				local.result = variables.transfer.importJson(local.json, variables.backupDir);

				expect(local.result.projectCodes).toBe(ArrayLen(local.before.projectCodes.rows));
				expect(local.result.tasks).toBe(ArrayLen(local.before.tasks.rows));
				expect(local.result.timeEntries).toBe(ArrayLen(local.before.timeEntries.rows));
				expect(FileExists(local.result.backupPath)).toBeTrue();
				expect(DeserializeJSON(FileRead(local.result.backupPath)).tables).toBe(local.replaced);
			});

			it("imports rows that point to a deleted project code or task as-is and counts them", function() {
				local.payload = variables.transfer.exportData();
				local.payload.tables.timeEntries.rows[1]["projectCode_id"] = "987654";
				local.payload.tables.timeEntries.rows[2]["task_id"] = "876543";
				local.entryIds = [local.payload.tables.timeEntries.rows[1].id, local.payload.tables.timeEntries.rows[2].id];

				local.result = variables.transfer.importJson(SerializeJSON(local.payload), variables.backupDir);

				expect(local.result.missingReferences).toBe(2);
				expect(rawQuery("SELECT projectCode_id FROM timeEntries WHERE id = #local.entryIds[1]#").projectCode_id).toBe(987654);
				expect(rawQuery("SELECT task_id FROM timeEntries WHERE id = #local.entryIds[2]#").task_id).toBe(876543);
			});

			it("reports no missing references for consistent data", function() {
				expect(variables.transfer.importJson(variables.transfer.exportJson(), variables.backupDir).missingReferences).toBe(0);
			});

			it("puts default backups in the db folder beside the app's databases", function() {
				local.dir = variables.transfer.defaultBackupDirectory();
				expect(local.dir).toMatch("/db/backups$");
				local.dbFolder = CreateObject("java", "java.io.File").init(GetDirectoryFromPath(local.dir));
				expect(CreateObject("java", "java.io.File").init(local.dbFolder, "development.sqlite").isFile()).toBeTrue();
				expect(CreateObject("java", "java.io.File").init(local.dbFolder.getParentFile(), "config").isDirectory()).toBeTrue();
			});

			it("writes default backups to that physical folder, not through a CFML mapping", function() {
				local.path = variables.transfer.writeBackup();
				try {
					local.file = CreateObject("java", "java.io.File").init(local.path);
					expect(local.file.isFile()).toBeTrue("Backup exists at #local.path# on disk");
					expect(local.file.getParent()).toBe(CreateObject("java", "java.io.File").init(variables.transfer.defaultBackupDirectory()).getPath());
				} finally {
					CreateObject("java", "java.io.File").init(local.path).delete();
				}
			});

			it("fills columns missing from an older file with their defaults", function() {
				local.payload = variables.transfer.exportData();
				ArrayDelete(local.payload.tables.tasks.columns, "isReview");
				for (local.row in local.payload.tables.tasks.rows) {
					StructDelete(local.row, "isReview");
				}

				variables.transfer.importJson(SerializeJSON(local.payload), variables.backupDir);

				expect(model("Task").count(where = "isReview = 1")).toBe(0);
				expect(model("Task").count()).toBe(ArrayLen(local.payload.tables.tasks.rows));
			});

			describe("rejects an unusable file and leaves data unchanged", function() {

				it("when it is not JSON", function() {
					expectRejected("not json at all");
				});

				it("when it is not a Timekeeper export", function() {
					expectRejected(SerializeJSON({format = "something-else", formatVersion = 1, tables = {}}));
				});

				it("when its format version is newer than the app", function() {
					local.payload = variables.transfer.exportData();
					local.payload.formatVersion = 99;
					expectRejected(SerializeJSON(local.payload));
				});

				it("when it has an unknown table", function() {
					local.payload = variables.transfer.exportData();
					local.payload.tables["users"] = {columns = ["id"], rows = []};
					expectRejected(SerializeJSON(local.payload));
				});

				it("when it has an unknown column", function() {
					local.payload = variables.transfer.exportData();
					ArrayAppend(local.payload.tables.tasks.columns, "dropTables");
					expectRejected(SerializeJSON(local.payload));
				});

				it("when a row has no value for a required reference", function() {
					local.payload = variables.transfer.exportData();
					StructDelete(local.payload.tables.timeEntries.rows[1], "projectCode_id");
					expectRejected(SerializeJSON(local.payload));
				});

				it("when the database rejects a row, rolling back the whole import", function() {
					local.payload = variables.transfer.exportData();
					ArrayAppend(local.payload.tables.timeEntries.rows, Duplicate(local.payload.tables.timeEntries.rows[1]));
					expectRejected(SerializeJSON(local.payload));
				});

			});

		});
	}

	/**
	 * Reset the tables to a known set of rows covering the cases the export must preserve.
	 * @return void
	 */
	private void function seed() {
		model("TimeEntry").deleteAll(softDelete = false, includeSoftDeletes = true);
		model("Task").deleteAll(softDelete = false, includeSoftDeletes = true);
		model("ProjectCode").deleteAll(softDelete = false, includeSoftDeletes = true);

		local.code = model("ProjectCode").create(code = 9201, description = "Transfer spec", active = 1, isDefault = 1);
		local.deleted = model("ProjectCode").create(code = 9202, description = "Transfer spec deleted", active = 0);
		local.deleted.delete();
		variables.deletedCodeId = local.deleted.id;

		local.task = model("Task").create(
			projectCode_id = local.code.id,
			title = "Review it",
			url = "https://dev.azure.com/org/proj/_git/repo/pullrequest/42",
			isReview = 1
		);
		model("TimeEntry").create(
			task_id = local.task.id,
			projectCode_id = local.code.id,
			startedAt = "2001-02-03 09:00:00",
			endedAt = "2001-02-03 09:45:00",
			notes = "Line one" & Chr(10) & "Line two, with ""quotes"" and ünïcode"
		);
		variables.runningId = model("TimeEntry").create(projectCode_id = local.code.id, startedAt = "2001-02-03 10:00:00").id;
		variables.adhocId = model("TimeEntry").create(
			projectCode_id = local.code.id,
			startedAt = "2001-02-03 08:00:00",
			endedAt = "2001-02-03 08:15:00"
		).id;
		rawQuery("UPDATE timeEntries SET notes = '' WHERE id = #variables.adhocId#");
	}

	/**
	 * Every row of every table as "storage type:value" strings, so a round trip
	 * that changes a value or its SQLite storage type is detected.
	 * @return Struct of table name to array of row strings.
	 */
	private struct function snapshot() {
		local.rv = {};
		for (local.tableName in ["projectCodes", "tasks", "timeEntries"]) {
			local.info = rawQuery("PRAGMA table_info(""#local.tableName#"")");
			local.parts = [];
			for (local.r = 1; local.r <= local.info.recordCount; local.r++) {
				ArrayAppend(local.parts, "typeof(""#local.info.name[local.r]#"") || ':' || IFNULL(CAST(""#local.info.name[local.r]#"" AS TEXT), '<null>')");
			}
			local.rows = rawQuery("
				SELECT #ArrayToList(local.parts, " || '|' || ")# AS signature
				FROM ""#local.tableName#""
				ORDER BY id
			");
			local.rv[local.tableName] = ListToArray(ValueList(local.rows.signature, Chr(30)), Chr(30));
		}
		return local.rv;
	}

	/**
	 * Assert an import is rejected and the data is unchanged afterwards.
	 * @json Document to import.
	 * @return void
	 */
	private void function expectRejected(required string json) {
		local.before = snapshot();
		variables.pendingJson = arguments.json;
		expect(function() {
			variables.transfer.importJson(variables.pendingJson, variables.backupDir);
		}).toThrow(type = "DataTransfer.InvalidFile");
		expect(snapshot()).toBe(local.before);
	}

	/**
	 * Run SQL against the active (test) datasource.
	 * @sql SQL to run.
	 * @return Query result.
	 */
	private query function rawQuery(required string sql) {
		return QueryExecute(arguments.sql, {}, {datasource = get("dataSourceName")});
	}

}
