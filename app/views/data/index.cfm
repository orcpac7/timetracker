<cfoutput>
<h1>Data</h1>

<h2 class="h4 mt-4">Export</h2>
<p>Download every project code, task and time entry as a JSON file, for a backup or to move to another computer.</p>
<p>#linkTo(text="Download export", route="dataExport", class="btn btn-primary")#</p>

<h2 class="h4 mt-4">Import</h2>
<div class="alert alert-warning">
	Importing <strong>replaces all current data</strong> with the contents of the file.
	Current data is backed up to <code>db/backups/</code> first.
</div>
#startFormTag(route="dataImport", method="post", multipart=true)#
	<div class="mb-3">#fileFieldTag(name="dataFile", label="Export file", accept=".json,application/json", class="form-control")#</div>
	#submitTag(value="Import and replace all data", class="btn btn-danger", onclick="return confirm('Replace all current data with this file?');")#
#endFormTag()#
</cfoutput>
