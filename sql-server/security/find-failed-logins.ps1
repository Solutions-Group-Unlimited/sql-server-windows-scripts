# What it does: finds failed SQL Server logins (error 18456) with login, client and state. It accepts self-signed server certificates.
# Needs:        Windows PowerShell 5.1 and the SqlServer module (Install-Module SqlServer)
# Permissions:  the right to read the error log (see search-error-logs.ps1)
# Changes:      nothing on the servers; writes a CSV report on this PC
# Explanation:  https://www.solutionsgroupunlimited.com/guides/find-failed-sql-server-logins-error-18456
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [string[]]$ServerInstance = @('SQL01', 'SQL02', 'SQL03\SALES'),
    [int[]]$LogNumber         = @(0, 1),               # 0 = current error log, 1 = the one before, ...
    [string]$CsvPath          = "$env:USERPROFILE\Desktop\FailedLogins.csv"
)
Import-Module SqlServer -ErrorAction Stop

# "Login failed for user 'x'. Reason: .... [CLIENT: 10.1.2.3]" (the Reason and CLIENT parts are not always there)
$pattern = "^Login failed for user '(?<login>.*?)'\.(?:\s+Reason:\s+(?<reason>.*?))?\s*(?:\[CLIENT:\s*(?<client>[^\]]*)\])?\s*$"
$found   = [System.Collections.Generic.List[object]]::new()
$failed  = [System.Collections.Generic.List[object]]::new()

foreach ($instance in $ServerInstance) {
    foreach ($n in $LogNumber) {
        try {
            # The message lines, and the "Error: 18456, Severity: 14, State: N." lines written just before them
            # SqlServer module 22+ encrypts by default; -TrustServerCertificate accepts the self-signed certificate
            # most instances use (remove it where the server has a trusted certificate)
            $messages = Invoke-Sqlcmd -ServerInstance $instance -Database master -QueryTimeout 300 -ErrorAction Stop -TrustServerCertificate `
                                      -Query "EXECUTE sys.sp_readerrorlog $n, 1, N'Login failed for user';"
            $states   = Invoke-Sqlcmd -ServerInstance $instance -Database master -QueryTimeout 300 -ErrorAction Stop -TrustServerCertificate `
                                      -Query "EXECUTE sys.sp_readerrorlog $n, 1, N'Error: 18456';"
        }
        catch {
            $failed.Add([pscustomobject]@{ Instance = $instance; Log = $n; Error = $_.Exception.Message })
            continue
        }

        # Pair each message with the state line that has the same time stamp (in order, when several share one)
        $stateAt = @{}
        foreach ($s in $states) {
            if ($s.Text -notmatch 'State:\s*(\d+)') { continue }
            $key = ([datetime]$s.LogDate).Ticks
            if (-not $stateAt.ContainsKey($key)) { $stateAt[$key] = [System.Collections.Generic.Queue[int]]::new() }
            $stateAt[$key].Enqueue([int]$Matches[1])
        }
        foreach ($m in $messages) {
            $hit = [regex]::Match([string]$m.Text, $pattern)
            if (-not $hit.Success) { continue }
            $key   = ([datetime]$m.LogDate).Ticks
            $state = if ($stateAt.ContainsKey($key) -and $stateAt[$key].Count -gt 0) { $stateAt[$key].Dequeue() } else { $null }
            $found.Add([pscustomobject]@{
                Time     = $m.LogDate
                Instance = $instance
                Login    = $hit.Groups['login'].Value
                State    = $state
                Client   = $hit.Groups['client'].Value
                Reason   = $hit.Groups['reason'].Value
            })
        }
    }
}

$found | Sort-Object Time -Descending | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding UTF8

# One line per instance, login, client and state: how often, first and last time
$found | Group-Object Instance, Login, Client, State | Sort-Object Count -Descending | ForEach-Object {
    $times = $_.Group.Time | Sort-Object
    [pscustomobject]@{
        Count    = $_.Count
        Instance = $_.Group[0].Instance
        Login    = $_.Group[0].Login
        Client   = $_.Group[0].Client
        State    = $_.Group[0].State
        First    = $times[0]
        Last     = $times[-1]
        Reason   = $_.Group[0].Reason
    }
} | Format-Table -AutoSize -Wrap

"{0} failed logins from {1} instances written to {2}" -f $found.Count, $ServerInstance.Count, $CsvPath
foreach ($f in $failed) { Write-Warning "$($f.Instance), log $($f.Log): $($f.Error)" }
