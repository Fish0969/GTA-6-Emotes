# Everything in one go: tools, settings, reading GTA VI, converting the emotes of emotes.txt, installing.
# Run BUILD.cmd. A second run goes on where the first one stopped.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot; Set-Location $Root
$Tools = Join-Path $Root 'tools\bin'; New-Item -ItemType Directory -Force $Tools, (Join-Path $Root 'work\tools') | Out-Null
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
function Need($cmd, $what, $url) { if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "$what is missing. Install it from $url, then run BUILD.cmd again." } }
function Get($url, $file) { Write-Host "downloading $url"; Invoke-WebRequest $url -OutFile $file -UseBasicParsing }
function Release($repo, $pattern) {  # the newest release file of a GitHub project whose name matches
    $r = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -UseBasicParsing
    ($r.assets | Where-Object { $_.name -like $pattern } | Select-Object -First 1).browser_download_url
}
function Ask($what, $test) {
    while ($true) { $p = (Read-Host "Where is $what? Paste the folder").Trim('" '); if ($p -and (& $test $p)) { return $p }; Write-Host 'That is not it, try again.' -ForegroundColor Yellow }
}
try {
    Need python 'Python 3.11 or newer' 'https://www.python.org/downloads/ (tick "Add python.exe to PATH")'
    Need git 'Git' 'https://git-scm.com/downloads'
    Need dotnet 'The .NET SDK (10 or newer)' 'https://dotnet.microsoft.com/download'
    if (-not (dotnet --list-sdks | Where-Object { [int]($_.Split('.')[0]) -ge 10 })) { throw '.NET SDK 10 or newer is missing: https://dotnet.microsoft.com/download' }

    Write-Host "`n[1/6] Tools"
    $six = Join-Path $Tools 'sixng\sixng.exe'
    if (-not (Test-Path $six)) { $z = Join-Path $Tools 'sixng.zip'; Get (Release 'holdmysocks/SixNG' '*windows-x64.zip') $z; Expand-Archive $z (Join-Path $Tools 'sixng') -Force; Remove-Item $z }
    $or = Get-ChildItem (Join-Path $Tools 'openrage') -Recurse -Filter 'openrage-cli.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $or) { $z = Join-Path $Tools 'openrage.zip'; Get (Release 'ragetools/openrage' 'openrage-*-windows-x64.zip') $z; Expand-Archive $z (Join-Path $Tools 'openrage') -Force; Remove-Item $z
        $or = Get-ChildItem (Join-Path $Tools 'openrage') -Recurse -Filter 'openrage-cli.exe' | Select-Object -First 1 }
    $names = Join-Path $or.DirectoryName 'gta6_names\vocabulary.txt'   # the names of the game's files, OpenRage looks for them next to itself
    if (-not (Test-Path $names)) { New-Item -ItemType Directory -Force (Split-Path $names) | Out-Null; Get 'https://raw.githubusercontent.com/ragetools/openrage/main/assets/gta6_names/vocabulary.txt' $names }
    $rada = Join-Path $Root 'work\tools\radadec.exe'
    if (-not (Test-Path $rada)) { Get (Release 'GhostScissors/RadA-Decoder' 'radadec.exe') $rada }
    python -m pip install -q -r requirements.txt; if ($LASTEXITCODE) { throw 'pip could not install the Python packages' }
    if (-not (Test-Path 'exporter\bin\Release\net10.0\FortniteExport.exe')) { & powershell -NoProfile -ExecutionPolicy Bypass -File exporter\setup.ps1; if ($LASTEXITCODE) { throw 'the exporter could not be built' } }

    Write-Host "`n[2/6] Settings"
    if (-not (Test-Path config.json)) {
        $c = Get-Content config.example.json -Raw | ConvertFrom-Json
        $fn = Get-ChildItem "$env:ProgramData\Epic\EpicGamesLauncher\Data\Manifests\*.item" -ErrorAction SilentlyContinue | ForEach-Object { Get-Content $_ -Raw | ConvertFrom-Json } | Where-Object { $_.DisplayName -eq 'Fortnite' } | Select-Object -First 1
        $paks = if ($fn) { Join-Path $fn.InstallLocation 'FortniteGame\Content\Paks' }
        if (-not ($paks -and (Test-Path $paks))) { $paks = Join-Path (Ask 'Fortnite (the folder with FortniteGame in it)' { param($p) Test-Path (Join-Path $p 'FortniteGame\Content\Paks') }) 'FortniteGame\Content\Paks' }
        $c.fortnite = $paks
        $c.gta6 = Ask 'GTA VI (the folder with anim.rpf in it)' { param($p) (Test-Path (Join-Path $p 'anim.rpf')) -and (Get-ChildItem $p -Filter 'game_scarlett*.exe') }
        $c.launcher = Ask 'your launcher (the folder with vise_core.dll in it)' { param($p) Test-Path (Join-Path $p 'vise_core.dll') }
        $c.sixng = $six; $c.openrage = $or.FullName
        $c | ConvertTo-Json | Set-Content config.json -Encoding UTF8
    }
    Write-Host "Fortnite, GTA VI and the launcher are written in config.json."

    Write-Host "`n[3/6] Reading your GTA VI (the first time about 10 minutes)"
    python emotes.py setup; if ($LASTEXITCODE) { throw 'setup stopped' }
    Write-Host "`n[4/6] Emotes out of Fortnite and onto GTA VI's skeleton (one to two hours for all of emotes.txt)"
    python emotes.py add '@emotes.txt'; if ($LASTEXITCODE) { throw 'add stopped' }
    Write-Host "`n[5/6] Into the game (close GTA VI)"
    python emotes.py install; if ($LASTEXITCODE) { throw 'install stopped' }
    Write-Host "`n[6/6] Done. Start the game and hold D-pad Left (or Z)." -ForegroundColor Green
} catch { Write-Host "`n$($_.Exception.Message)" -ForegroundColor Red; exit 1 }
