<cfscript>
// Place helper functions here that should be available for use in all view pages of your application.

// Turn a whole-minute count into "1h 25m" (or "25m" under an hour).
function formatMinutes(numeric minutes) {
    var m = Int(arguments.minutes);
    if (m < 0) {
        m = 0;
    }
    if (m == 0) {
        return "<1m";
    }
    var h = Int(m / 60);
    var mm = m % 60;
    return (h > 0 ? h & "h " : "") & mm & "m";
}

// Whole minutes as decimal hours to two places, e.g. 90 -> "1.50".
function formatHours(numeric minutes) {
	local.m = Max(Int(arguments.minutes), 0);
	return NumberFormat(local.m / 60, "0.00");
}
</cfscript>
