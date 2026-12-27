# What it does: compares logins, SIDs, password fingerprints, server roles and permissions between two instances.
# Needs:        Windows PowerShell 5.1, login-fingerprint.sql (same folder), Windows authentication
# Permissions:  sysadmin on both instances
# Changes:      nothing
# Explanation:  https://www.solutionsgroupunlimited.com/guides/transfer-sql-server-logins-sid-password
# Tested on:    Windows 11, Windows PowerShell 5.1 and SQL Server 2025 Express (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

param(
    [Parameter(Mandatory)] [string]$Source,
    [Parameter(Mandatory)] [string]$Target,
    [string]$QueryFile = (Join-Path $PSScriptRoot 'login-fingerprint.sql')
)
$ErrorActionPreference = 'Stop'
$query = Get-Content -Raw $QueryFile

function Get-LoginRows([string]$server) {
    $cn = New-Object System.Data.SqlClient.SqlConnection "Server=$server;Database=master;Integrated Security=True"
    $cn.Open()
    try {
        $da = New-Object System.Data.SqlClient.SqlDataAdapter ($query, $cn)
        $t = New-Object System.Data.DataTable
        [void]$da.Fill($t)
        $t.Rows | ForEach-Object {
            [pscustomobject]@{ Login = $_.name; Line = ($_.ItemArray -join ' | ') }
        }
    } finally { $cn.Close() }
}

$a = Get-LoginRows $Source
$b = Get-LoginRows $Target
Compare-Object $a $b -Property Line -PassThru |
    Sort-Object Login, SideIndicator |
    Select-Object @{n='Server'; e={ if ($_.SideIndicator -eq '<=') { $Source } else { $Target } }}, Line |
    Format-Table -AutoSize -Wrap
