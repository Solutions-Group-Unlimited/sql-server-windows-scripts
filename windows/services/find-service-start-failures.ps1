# What it does: finds services that failed to start, stopped with an error or crashed, on several servers.
# Needs:        Windows PowerShell 5.1
# Permissions:  Event Log Readers (or administrator) on each server, and Remote Event Log Management allowed in the firewall
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/windows-service-failed-to-start-event-7000
# Tested on:    Windows 11, Windows PowerShell 5.1 against the local computer (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ComputerName = @('SERVER01', 'SERVER02', 'SERVER03'),
    [datetime]$StartTime    = (Get-Date).AddDays(-1),
    [string]$Name           = '',      # part of a service or program name; empty = every service failure
    [string]$CsvPath        = "$env:USERPROFILE\Desktop\ServiceFailures.csv"
)

# Service Control Manager events about a service that failed to start, stopped with an error or crashed.
$scmIds  = 7000, 7001, 7009, 7011, 7023, 7024, 7031, 7034, 7038, 7041
$filters = @(
    @{ LogName = 'System';      ProviderName = 'Service Control Manager'; Id = $scmIds; StartTime = $StartTime },
    @{ LogName = 'Application'; Level = 1, 2; StartTime = $StartTime }
)

$found  = [System.Collections.Generic.List[object]]::new()
$failed = [System.Collections.Generic.List[object]]::new()

foreach ($computer in $ComputerName) {
    foreach ($filter in $filters) {
        try {
            $events = Get-WinEvent -ComputerName $computer -FilterHashtable $filter -ErrorAction Stop
        }
        catch {
            # "No events were found" is an error in Get-WinEvent; here it just means nothing matched.
            if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { continue }
            $failed.Add([pscustomobject]@{ Computer = $computer; Log = $filter.LogName; Error = $_.Exception.Message })
            continue
        }

        foreach ($e in $events) {
            $isMatch = (-not $Name) -or
                       ($e.Message -and $e.Message.IndexOf($Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or
                       ($e.ProviderName.IndexOf($Name, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
            if (-not $isMatch) { continue }

            # Every Application error would be too much: keep the crash reports (Application Error 1000,
            # .NET Runtime 1026), plus the service's own errors when -Name is given.
            $isCrash = ($e.ProviderName -eq 'Application Error' -and $e.Id -eq 1000) -or
                       ($e.ProviderName -eq '.NET Runtime' -and $e.Id -eq 1026)
            if ($e.LogName -eq 'Application' -and -not $Name -and -not $isCrash) { continue }

            $found.Add([pscustomobject]@{
                Time     = $e.TimeCreated
                Computer = $computer
                Log      = $e.LogName
                Source   = $e.ProviderName
                EventId  = $e.Id
                Message  = ($e.Message -replace '\s+', ' ').Trim()
            })
        }
    }
}

$sorted = $found | Sort-Object Time -Descending
$sorted | Format-Table Time, Computer, Source, EventId, Message -AutoSize -Wrap
$sorted | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8
"{0} events from {1} computers ({2} logs could not be read) written to {3}" -f $found.Count, $ComputerName.Count, $failed.Count, $CsvPath

foreach ($f in $failed) { Write-Warning "$($f.Computer) $($f.Log): $($f.Error)" }
