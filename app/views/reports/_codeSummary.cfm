<cfoutput>
<cfif ArrayLen(variables.codeSummary)>
	<div id="codeSummary" style="font-family:Calibri, Arial, sans-serif; font-size:11pt; color:##000000; margin:8pt 0 12pt 0;">
		<div style="font-size:12pt; font-weight:bold; margin-bottom:4pt;">Summary by project code</div>
		<table cellpadding="0" cellspacing="0" border="0" style="border-collapse:collapse;">
			<tr>
				<th align="left" style="font-size:11pt; padding:2pt 12pt 2pt 0; border-bottom:1px solid ##000000;">Code</th>
				<th align="left" style="font-size:11pt; padding:2pt 12pt 2pt 0; border-bottom:1px solid ##000000;">Description</th>
				<th align="right" style="font-size:11pt; padding:2pt 0; border-bottom:1px solid ##000000;">Hours</th>
			</tr>
			<cfloop array="#variables.codeSummary#" index="local.row">
				<tr>
					<td style="font-size:11pt; padding:2pt 12pt 2pt 0;">#encodeForHtml(local.row.code)#</td>
					<td style="font-size:11pt; padding:2pt 12pt 2pt 0;">#encodeForHtml(local.row.description)#<cfif local.row.excluded> (non-billable)</cfif></td>
					<td align="right" style="font-size:11pt; padding:2pt 0;">#formatHours(local.row.minutes)#</td>
				</tr>
			</cfloop>
			<tr>
				<td colspan="2" style="font-size:11pt; font-weight:bold; padding:2pt 12pt 2pt 0; border-top:1px solid ##000000;">Total<cfif NOT variables.includeExcluded> (billable only)</cfif></td>
				<td align="right" style="font-size:11pt; font-weight:bold; padding:2pt 0; border-top:1px solid ##000000;">#formatHours(variables.grandTotalMinutes)#</td>
			</tr>
		</table>
	</div>
</cfif>
</cfoutput>
