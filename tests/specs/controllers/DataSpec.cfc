component extends="wheels.WheelsTest" {

	function run() {
		describe("Data export download", function() {

			beforeEach(function() {
				variables.originalDeliver = get(functionName = "sendFile", name = "deliver");
				set(functionName = "sendFile", deliver = false);
			});

			afterEach(function() {
				set(functionName = "sendFile", deliver = variables.originalDeliver);
			});

			it("sends the export as a JSON attachment", function() {
				local.c = application.wo.controller("data", {controller = "data", action = "download"});
				local.c.$callAction(action = "download");
				local.files = local.c.getFiles();

				expect(ArrayLen(local.files)).toBe(1);
				local.sent = local.files[1];
				try {
					expect(local.sent.disposition).toBe("attachment");
					expect(local.sent.mime).toBe("application/json");
					expect(local.sent.name).toMatch("^timekeeper-export-\d{8}-\d{6}\.json$");
					local.payload = DeserializeJSON(FileRead(local.sent.file, "utf-8"));
					expect(local.payload.format).toBe("timekeeper-export");
					expect(local.payload.tables).toHaveKey("timeEntries");
				} finally {
					if (FileExists(local.sent.file)) {
						FileDelete(local.sent.file);
					}
				}
			});

		});
	}

}
