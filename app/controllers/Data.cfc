component extends="Controller" {

	function config() {
		super.config();
		verifies(only = "upload", post = true, handler = "redirectToIndex");
	}

	/**
	 * Show the export and import page.
	 * @return void
	 */
	public void function index() {
	}

	/**
	 * Send all data as a JSON file download.
	 * @return void
	 */
	public void function download() {
		local.path = "ram://timekeeper-export-" & CreateUUID() & ".json";
		FileWrite(local.path, model("DataTransfer").exportJson(), "utf-8");
		sendFile(
			file = local.path,
			name = "timekeeper-export-" & DateTimeFormat(Now(), "yyyymmdd-HHnnss") & ".json",
			type = "application/json",
			disposition = "attachment",
			deleteFile = true
		);
		renderNothing();
	}

	/**
	 * Replace all data with an uploaded export file.
	 * @return void
	 */
	public void function upload() {
		if (!Len(form.dataFile ?: "")) {
			flashInsert(error = "Choose an export file to import.");
			redirectToIndex();
			return;
		}

		local.uploaded = FileUpload(GetTempDirectory(), "dataFile", "", "makeUnique");
		local.uploadedPath = local.uploaded.serverDirectory & "/" & local.uploaded.serverFile;
		try {
			local.result = model("DataTransfer").importJson(FileRead(local.uploadedPath, "utf-8"));
			flashInsert(success = "Imported #local.result.projectCodes# project codes, #local.result.tasks# tasks and #local.result.timeEntries# time entries. Previous data backed up to db/backups/#GetFileFromPath(local.result.backupPath)#.");
			if (local.result.missingReferences) {
				flashInsert(warning = "#local.result.missingReferences# imported row(s) point to a project code or task that was deleted before the export. They were imported as they are.");
			}
		} catch (DataTransfer.InvalidFile e) {
			flashInsert(error = "Import failed; nothing was changed. #e.message#");
		} finally {
			if (FileExists(local.uploadedPath)) {
				FileDelete(local.uploadedPath);
			}
		}
		redirectToIndex();
	}

	private void function redirectToIndex() {
		redirectTo(route = "data");
	}

}
