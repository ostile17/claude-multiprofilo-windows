# Suite di test di SmistatoreLink.ps1. Lavora in -Base (cartella temporanea), non apre Claude e non tocca un'installazione reale.
# Uso: powershell -ExecutionPolicy Bypass -File .\tests\run-tests-smistatore.ps1 -Script .\SmistatoreLink.ps1 -Base $env:TEMP\cmp-test-link [-Registro]
# -Registro prova installazione e rimozione su chiavi di prova in HKCU\Software\ClaudeSmistatoreTest, cancellate alla fine.
param([string]$Script, [string]$Base, [switch]$Registro)
$ErrorActionPreference = 'Stop'
$script:fail = 0
function Check($label, [bool]$cond) { if ($cond) { "PASS  $label" } else { "FAIL  $label"; $script:fail++ } }

$Script = (Resolve-Path -LiteralPath $Script).ProviderPath
if (Test-Path -LiteralPath $Base) { Remove-Item -LiteralPath $Base -Recurse -Force }
$lavoro = Join-Path $Base 'radice test è'
New-Item -ItemType Directory -Force $lavoro | Out-Null
"== PowerShell $($PSVersionTable.PSVersion)"

# Con questa variabile gli script definiscono le funzioni ed escono senza fare nulla.
$env:CLAUDE_SMISTATORE_TEST = '1'
. $Script
$copia = Join-Path $lavoro 'funzioni.ps1'
Set-Content -LiteralPath $copia -Value $Smista -Encoding UTF8
. $copia
Remove-Item Env:CLAUDE_SMISTATORE_TEST

# 1 cartella del profilo dalla riga di comando
$exe = 'C:\Program Files\WindowsApps\Claude_1.0_x64__abc\app\Claude.exe'
Check 'riga: principale senza cartella' ((Get-CartellaDati "`"$exe`"") -eq '')
Check 'riga: --user-data-dir="..."' ((Get-CartellaDati "`"$exe`" --user-data-dir=`"C:\P r\uno`"") -eq 'C:\P r\uno')
Check 'riga: "--user-data-dir=..."' ((Get-CartellaDati "`"$exe`" `"--user-data-dir=C:\P r\uno`"") -eq 'C:\P r\uno')
Check 'riga: --user-data-dir=... senza virgolette' ((Get-CartellaDati "$exe --user-data-dir=C:\P\uno\") -eq 'C:\P\uno')

# 2 scelta dell'istanza (processi simulati)
function Proc($id, $path, $cmd) { [pscustomobject]@{ ProcessId = $id; ExecutablePath = $path; CommandLine = $cmd } }
$principale = Proc 10 $exe "`"$exe`""
$uno = Proc 20 $exe "`"$exe`" --user-data-dir=`"C:\P\uno`""
$due = Proc 30 $exe "`"$exe`" --user-data-dir=`"C:\P\due`""
$figlio = Proc 21 $exe "`"$exe`" --type=renderer --user-data-dir=`"C:\P\uno`""
$code = Proc 40 'C:\P\uno\claude-code\2.1.0\claude.exe' 'claude.exe'
$tutti = @($code, $figlio, $principale, $uno, $due)
Check 'scelta: profilo usato per ultimo' ((Select-Istanza $tutti @(99, 20, 10)) -eq 'C:\P\uno')
Check 'scelta: principale usato per ultimo' ((Select-Istanza $tutti @(99, 10, 20)) -eq '')
Check 'scelta: tra due profili vince il piu recente' ((Select-Istanza $tutti @(30, 20)) -eq 'C:\P\due')
Check 'scelta: ignora Claude Code e i processi figli' ((Select-Istanza $tutti @(40, 21, 30)) -eq 'C:\P\due')
Check 'scelta: nessuna finestra, un solo profilo attivo' ((Select-Istanza @($uno, $figlio, $code) @(99)) -eq 'C:\P\uno')
Check 'scelta: nessuna finestra, piu istanze -> principale' ((Select-Istanza $tutti @(99)) -eq '')
Check 'scelta: nessuna istanza -> principale' ((Select-Istanza @() @(99)) -eq '')

# 3 argomenti per Claude
Check 'argomenti: profilo e link tra virgolette' ((Get-Argomenti 'C:\P r\uno' 'claude://x') -eq '--user-data-dir="C:\P r\uno" "claude://x"')
Check 'argomenti: principale solo link' ((Get-Argomenti '' 'claude://x') -eq '"claude://x"')

# 4 convalida del link: smista.vbs reale con uno smista.ps1 finto che scrive cosa riceve
Set-Content -LiteralPath (Join-Path $lavoro 'smista.vbs') -Value $Vbs -Encoding Unicode
Set-Content -LiteralPath (Join-Path $lavoro 'smista.ps1') -Encoding UTF8 -Value '[IO.File]::WriteAllText((Join-Path $PSScriptRoot "ricevuto.txt"), $env:CLAUDE_SMISTATORE_LINK)'
$ricevuto = Join-Path $lavoro 'ricevuto.txt'
function Send-Link([string]$argomenti) {
  $p = Start-Process (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList "//B `"$(Join-Path $lavoro 'smista.vbs')`" $argomenti" -PassThru -Wait
  return $p.ExitCode
}
foreach ($k in @(
    @('altro protocollo', '"https://example.com"'), @('spazio', '"claude://a b"'), @('barra verticale', '"claude://x|calc"'),
    @('barra rovesciata', '"claude://a\b"'), @('accento grave', '"claude://a`b"'), @('parentesi angolare', '"claude://a>b"'),
    @('nessun argomento', ''), @('due argomenti', '"claude://a" "--x"'))) {
  Check "link rifiutato: $($k[0])" ((Send-Link $k[1]) -eq 1)
}
Start-Sleep -Seconds 1
Check 'link rifiutati: smista.ps1 mai avviato' (-not (Test-Path -LiteralPath $ricevuto))
$valido = 'claude://prova/a-b_c?code=A1%2Bz&state=x''$(y);*#fine'
$uscita = Send-Link "`"$valido`""
$sw = [Diagnostics.Stopwatch]::StartNew()
while (-not (Test-Path -LiteralPath $ricevuto) -and $sw.Elapsed.TotalSeconds -lt 15) { Start-Sleep -Milliseconds 100 }
Start-Sleep -Milliseconds 300
Check 'link valido: arriva intatto a smista.ps1' ($uscita -eq 0 -and (Test-Path -LiteralPath $ricevuto) -and [IO.File]::ReadAllText($ricevuto) -ceq $valido)

# 5 installazione e rimozione su chiavi di prova (solo con -Registro)
if ($Registro) {
  $radice = 'HKCU:\Software\ClaudeSmistatoreTest'
  if (Test-Path $radice) { throw "$radice esiste gia: controllala e cancellala prima di riprovare." }
  # Le funzioni dello script leggono queste variabili: le sposto tutte sotto la chiave di prova.
  $Cartella = Join-Path $lavoro 'installazione'
  $ProgId = "$radice\Classes\ClaudeSmistatore.Link"; $App = "$radice\App"; $RegApps = "$radice\RegisteredApplications"
  $script:aperto = @()
  function Start-Process { $script:aperto += "$args" }   # non apre le Impostazioni
  try {
    New-Item $RegApps -Force | Out-Null
    Set-ItemProperty $RegApps 'AltraApp' 'Software\AltraApp'
    Installa | Out-Null
    $cmd = (Get-Item "$ProgId\shell\open\command").GetValue('')
    Check 'installa: file creati' ((Test-Path -LiteralPath "$Cartella\smista.vbs") -and (Test-Path -LiteralPath "$Cartella\smista.ps1"))
    Check 'installa: comando con il link tra virgolette' ($cmd -like '*wscript.exe" "*smista.vbs" "%1"')
    Check 'installa: protocollo claude dichiarato' ((Get-Item "$App\Capabilities\URLAssociations").GetValue('claude') -eq 'ClaudeSmistatore.Link')
    Check 'installa: app registrata' ((Get-Item $RegApps).GetValue('ClaudeSmistatore') -eq 'Software\ClaudeSmistatore\Capabilities')
    Check 'installa: apre le Impostazioni' ("$script:aperto" -match 'ms-settings:defaultapps')
    Installa | Out-Null
    Check 'installa: ripetibile' (Test-Path "$ProgId\shell\open\command")
    Set-Content -LiteralPath "$Cartella\registro.txt" 'x'
    Rimuovi | Out-Null
    Check 'rimuovi: chiavi cancellate' (-not (Test-Path $ProgId) -and -not (Test-Path $App))
    Check 'rimuovi: solo il proprio valore in RegisteredApplications' ($null -eq (Get-Item $RegApps).GetValue('ClaudeSmistatore') -and (Get-Item $RegApps).GetValue('AltraApp') -eq 'Software\AltraApp')
    Check 'rimuovi: cartella cancellata' (-not (Test-Path -LiteralPath $Cartella))
    Installa | Out-Null
    Set-Content -LiteralPath "$Cartella\estraneo.txt" 'x'
    Rimuovi | Out-Null
    Check 'rimuovi: conserva i file non suoi' (@(Get-ChildItem -LiteralPath $Cartella).Name -eq 'estraneo.txt')
    $errore = $null; try { Rimuovi | Out-Null } catch { $errore = $_ }
    Check 'rimuovi: ripetibile senza errori' ($null -eq $errore)
  } finally {
    if (Test-Path $radice) { Remove-Item $radice -Recurse -Force }
  }
  Check 'chiavi di prova cancellate' (-not (Test-Path $radice))
}
"== risultato: $script:fail falliti"
if ($script:fail) { exit 1 }
