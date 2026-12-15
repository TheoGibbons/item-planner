# Makes the zip that players install: the ItemPlanner and ItemPlanner_Data folders as they are in the last
# commit, and nothing else (not the database builder, its downloads and caches, or the tests).
#
#   powershell -ExecutionPolicy Bypass -File Addon\package.ps1
#
# Writes dist\ItemPlanner-<version>.zip at the top of the repo, with the version from ItemPlanner.toc.
# Stops if either folder has changes that are not committed, since the zip is made from the last commit.
# Then checks the zip: both folders, their .toc files, every file the .toc files name, the licences, and that the
# changelog has the version.

$ErrorActionPreference = 'Stop'
$folders = @('ItemPlanner', 'ItemPlanner_Data')

$repo = git -C $PSScriptRoot rev-parse --show-toplevel
if ($LASTEXITCODE -ne 0 -or -not $repo) {
    throw 'This script must stay in the Addon folder of the ItemPlanner repo.'
}

$toc = Join-Path $PSScriptRoot 'ItemPlanner\ItemPlanner.toc'
$match = Select-String -Path $toc -Pattern '^## Version:\s*(\S+)'
if (-not $match) {
    throw "ItemPlanner.toc has no '## Version:' line."
}
$version = $match.Matches[0].Groups[1].Value

$changes = git -C $repo status --porcelain -- Addon/ItemPlanner Addon/ItemPlanner_Data
if ($changes) {
    Write-Host 'These files have changes that are not committed, so the zip would leave them out:'
    $changes | ForEach-Object { Write-Host "  $_" }
    Write-Host 'Commit them, then run this again.'
    exit 1
}

$dist = Join-Path $repo 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$zip = Join-Path $dist "ItemPlanner-$version.zip"
if (Test-Path $zip) {
    Remove-Item $zip
}
# HEAD:Addon is the Addon folder of the last commit, so the zip starts at the two addon folders.
git -C $repo archive --format=zip "--output=$zip" HEAD:Addon $folders
if ($LASTEXITCODE -ne 0) {
    throw 'git archive failed.'
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$problems = New-Object System.Collections.Generic.List[string]
$files, $unpacked = 0, 0
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $entries = @{}
    foreach ($e in $archive.Entries) {
        $entries[$e.FullName] = $e
        if (-not $e.FullName.EndsWith('/')) {
            $files++
            $unpacked += $e.Length
        }
        $top = $e.FullName.Split('/')[0]
        if ($folders -notcontains $top) {
            $problems.Add("$($e.FullName) is outside the two addon folders.")
        }
    }
    foreach ($folder in $folders) {
        foreach ($needed in @("$folder.toc", 'LICENSE.txt')) {
            if (-not $entries.ContainsKey("$folder/$needed")) {
                $problems.Add("$folder/$needed is missing.")
            }
        }
        $tocEntry = $entries["$folder/$folder.toc"]
        if ($tocEntry) {
            $reader = New-Object IO.StreamReader($tocEntry.Open())
            try {
                $lines = $reader.ReadToEnd() -split "`r?`n"
            } finally {
                $reader.Dispose()
            }
            foreach ($line in $lines) {
                $line = $line.Trim()
                if ($line -and -not $line.StartsWith('#')) {
                    $path = "$folder/" + ($line -replace '\\', '/')
                    if (-not $entries.ContainsKey($path)) {
                        $problems.Add("$folder.toc names $line, which is not in the zip.")
                    }
                }
            }
        }
    }
    if (-not $entries.ContainsKey('ItemPlanner/THIRD-PARTY.txt')) {
        $problems.Add('ItemPlanner/THIRD-PARTY.txt is missing. The MIT licences in it must go with the zip.')
    }
    $changelog = $entries['ItemPlanner/CHANGELOG.md']
    if (-not $changelog) {
        $problems.Add('ItemPlanner/CHANGELOG.md is missing.')
    } else {
        $reader = New-Object IO.StreamReader($changelog.Open())
        try {
            $text = $reader.ReadToEnd()
        } finally {
            $reader.Dispose()
        }
        if ($text -notmatch ('(?m)^## ' + [regex]::Escape($version) + '(\s|$)')) {
            $problems.Add("CHANGELOG.md says nothing about version $version.")
        }
    }
} finally {
    $archive.Dispose()
}

if ($problems.Count -gt 0) {
    Write-Host "Made $zip, but it is not right:"
    $problems | ForEach-Object { Write-Host "  $_" }
    exit 1
}

$commit = git -C $repo rev-parse --short HEAD
$zipped = (Get-Item $zip).Length
Write-Host ('{0}: version {1} from commit {2}, {3} files, {4:N1} MB unpacked, {5:N1} MB zipped.' -f $zip, $version, $commit, $files, ($unpacked / 1MB), ($zipped / 1MB))
Write-Host 'Players unzip it into World of Warcraft\_forever_\Interface\AddOns.'
