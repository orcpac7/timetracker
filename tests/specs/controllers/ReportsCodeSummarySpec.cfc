component extends="wheels.WheelsTest" {

	function run() {
		describe("Daily report summary by project code", function() {

			beforeEach(function() {
				variables.reportDate = "2001-01-01";
				model("TimeEntry").deleteAll(
					where = "startedAt >= '2001-01-01 00:00:00' AND startedAt < '2001-01-02 00:00:00'"
				);

				variables.codeLow = fetchOrCreateCode(9101, "Summary spec low");
				variables.codeHigh = fetchOrCreateCode(9102, "Summary spec high");

				createEntry(variables.codeHigh.id, "09:00", "09:30");
				createEntry(variables.codeLow.id, "10:00", "11:00");
				createEntry(variables.codeLow.id, "13:00", "13:30");
			});

			it("lists hours per code, sorted by code, with a total", function() {
				local.html = renderAction("daily", "");
				local.summary = summaryBlock(local.html);

				assert(Len(local.summary), "Summary block is rendered");
				assert(Find("Summary spec low", local.summary) < Find("Summary spec high", local.summary), "Rows are sorted by code");
				assert(REFind("9101</td>\s*<td[^>]*>Summary spec low</td>\s*<td[^>]*>1\.50</td>", local.summary), "9101 shows 1.50 hours");
				assert(REFind("9102</td>\s*<td[^>]*>Summary spec high</td>\s*<td[^>]*>0\.50</td>", local.summary), "9102 shows 0.50 hours");
				assert(REFind(">2\.00</td>", local.summary), "Total shows 2.00 hours");
			});

			it("hides the summary on the email version unless times are shown", function() {
				assert(!Len(summaryBlock(renderAction("emailReport", ""))), "No summary without showTimes");
				assert(Len(summaryBlock(renderAction("emailReport", "1"))), "Summary with showTimes");
			});

			it("hides the summary on the notes version unless times are shown", function() {
				assert(!Len(summaryBlock(renderAction("notesReport", ""))), "No summary without showTimes");
				assert(Len(summaryBlock(renderAction("notesReport", "1"))), "Summary with showTimes");
			});

		});
	}

	/**
	 * Find a project code by number, creating it when missing (the test DB persists across runs).
	 * @code Numeric project code.
	 * @description Description to create it with.
	 * @return The ProjectCode model object.
	 */
	private any function fetchOrCreateCode(required numeric code, required string description) {
		local.pc = model("ProjectCode").findOne(where = "code = #arguments.code#");
		if (!IsObject(local.pc)) {
			local.pc = model("ProjectCode").create(
				code = arguments.code,
				description = arguments.description,
				active = 1,
				excludeFromReport = 0
			);
		}
		return local.pc;
	}

	/**
	 * Create a completed time entry on the spec's report date.
	 * @projectCodeId Project code id.
	 * @startTime Start time as HH:mm.
	 * @endTime End time as HH:mm.
	 * @return void
	 */
	private void function createEntry(required numeric projectCodeId, required string startTime, required string endTime) {
		model("TimeEntry").create(
			projectCode_id = arguments.projectCodeId,
			startedAt = variables.reportDate & " " & arguments.startTime & ":00",
			endedAt = variables.reportDate & " " & arguments.endTime & ":00",
			notes = "Summary spec entry"
		);
	}

	/**
	 * Run a Reports action for the spec's date and return its rendered HTML.
	 * @action Reports action name.
	 * @showTimes "1" to pass showTimes=1, otherwise empty.
	 * @return Rendered response body.
	 */
	private string function renderAction(required string action, required string showTimes) {
		params = {controller = "reports", action = arguments.action, date = variables.reportDate};
		if (arguments.showTimes == "1") {
			params.showTimes = "1";
		}
		local.c = application.wo.controller("reports", params);
		local.c.$callAction(action = arguments.action);
		return local.c.response();
	}

	/**
	 * Extract the summary block from rendered HTML.
	 * @html Rendered page.
	 * @return The summary block, or an empty string when absent.
	 */
	private string function summaryBlock(required string html) {
		local.start = Find('id="codeSummary"', arguments.html);
		if (!local.start) {
			return "";
		}
		local.stop = Find("</table>", arguments.html, local.start);
		return Mid(arguments.html, local.start, local.stop - local.start);
	}

}
