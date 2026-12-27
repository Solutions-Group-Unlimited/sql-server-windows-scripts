# What it does: lists Git repositories with uncommitted files, unpushed commits, branches without an upstream, or stashes.
# Needs:        PowerShell and git
# Permissions:  read access to the folders
# Changes:      nothing
# Explanation:  https://www.solutionsgroupunlimited.com/guides/find-unpushed-git-commits-in-all-repos
# Tested on:    Windows 11, Windows PowerShell 5.1 and Git (December 2026)
# Solutions Group Unlimited, MIT license (see LICENSE). No warranty. Read it before you run it.

# Lists Git repos under a folder that have uncommitted files, commits not pushed,
# branches with no upstream, or stashes. Read-only.
param([string]$Root = 'C:\Code')

Get-ChildItem -Path $Root -Directory -Recurse -Force -Filter .git -ErrorAction SilentlyContinue |
    ForEach-Object {
        $repo = $_.Parent.FullName
        $dirty   = @(git -C $repo status --porcelain).Count
        $stashes = @(git -C $repo stash list).Count
        $ahead   = 0
        $noUpstream = @()
        foreach ($b in git -C $repo for-each-ref refs/heads --format='%(refname:short)|%(upstream:short)|%(upstream:track)') {
            $name, $up, $track = $b -split '\|', 3
            if (-not $up) { $noUpstream += $name }
            elseif ($track -match 'ahead (\d+)') { $ahead += [int]$Matches[1] }
        }
        if ($dirty -or $stashes -or $ahead -or $noUpstream) {
            [pscustomobject]@{
                Repo = $repo; Uncommitted = $dirty; Unpushed = $ahead
                LocalOnlyBranches = $noUpstream -join ', '; Stashes = $stashes
            }
        }
    } | Format-Table -AutoSize -Wrap
