# What it does: searches the Windows Event Logs of several servers.
# Needs:        Windows PowerShell 5.1
# Permissions:  Event Log Readers (or administrator) on each server, and Remote Event Log Management allowed in the firewall
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/search-event-logs-on-multiple-servers
# Tested on:    Windows 11, Windows PowerShell 5.1 against the local computer (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ComputerName = @('SERVER01', 'SERVER02', 'SERVER03'),
    [string[]]$LogName      = @('Application', 'System'),
    [int[]]$Level           = @(1, 2),                 # 1 Critical, 2 Error, 3 Warning, 4 Information
    [datetime]$StartTime    = (Get-Date).AddHours(-24),
    [string]$Text           = '',                      # part of the message to look for; empty = all
    [string]$CsvPath        = "$env:USERPROFILE\Desktop\EventSearch.csv"
)

$filter  = @{ LogName = $LogName; Level = $Level; StartTime = $StartTime }
$found   = [System.Collections.Generic.List[object]]::new()
$failed  = [System.Collections.Generic.List[object]]::new()

foreach ($computer in $ComputerName) {
    try {
        $events = Get-WinEvent -ComputerName $computer -FilterHashtable $filter -ErrorAction Stop
    }
    catch {
        # "No events were found" is an error in Get-WinEvent; here it just means nothing matched.
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { continue }
        $failed.Add([pscustomobject]@{ Computer = $computer; Error = $_.Exception.Message })
        continue
    }

    foreach ($e in $events) {
        # The message text is not part of the filter, so it is checked here, case-insensitive.
        if ($Text -and -not ($e.Message -and
            $e.Message.IndexOf($Text, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) { continue }

        $found.Add([pscustomobject]@{
            Time     = $e.TimeCreated
            Computer = $computer
            Log      = $e.LogName
            Level    = $e.LevelDisplayName
            Source   = $e.ProviderName
            EventId  = $e.Id
            Message  = $e.Message
        })
    }
}

$sorted = $found | Sort-Object Time -Descending
$sorted | Format-Table Time, Computer, Level, Source, EventId, Message -AutoSize
$sorted | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} events from {1} computers ({2} could not be read) written to {3}" -f $found.Count, $ComputerName.Count, $failed.Count, $CsvPath

foreach ($f in $failed) { Write-Warning "$($f.Computer): $($f.Error)" }
