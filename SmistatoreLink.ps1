# claude-multiprofilo-windows: smistatore dei link claude:// (facoltativo).
# Manda i link claude:// all'istanza di Claude Desktop usata per ultima, invece che sempre alla principale.
# Uso: clic destro sul file > "Esegui con PowerShell", poi scegli dal menu.
#      Oppure: .\SmistatoreLink.ps1 installa | prova | rimuovi
# Non richiede privilegi di amministratore. Scrive solo nelle chiavi dell'utente (HKCU)
# e in %LOCALAPPDATA%\ClaudeSmistatore.
param([ValidateSet('', 'installa', 'prova', 'rimuovi')][string]$Azione = '')
$ErrorActionPreference = 'Stop'

$Cartella = Join-Path $env:LOCALAPPDATA 'ClaudeSmistatore'
$ProgId   = 'HKCU:\Software\Classes\ClaudeSmistatore.Link'
$App      = 'HKCU:\Software\ClaudeSmistatore'
$RegApps  = 'HKCU:\Software\RegisteredApplications'

$Vbs = @'
Option Explicit
Dim sh, fso, url, re, qui
If WScript.Arguments.Count <> 1 Then WScript.Quit 1
url = WScript.Arguments(0)
Set re = New RegExp
re.IgnoreCase = True
re.Pattern = "^claude:[A-Za-z0-9\-._~:/?#\[\]@!$&'()*+,;=%]*$"
If Not re.Test(url) Then WScript.Quit 1
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
qui = fso.GetParentFolderName(WScript.ScriptFullName)
sh.Environment("Process")("CLAUDE_SMISTATORE_LINK") = url
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & qui & "\smista.ps1""", 0, False
'@

$Smista = @'
param([switch]$Prova)
$ErrorActionPreference = 'Stop'

function Get-CartellaDati([string]$Cmd) {
  # Restituisce la cartella profilo, oppure '' per l'istanza principale
  if ($Cmd -match '"--user-data-dir=([^"]+)"') { return $Matches[1].TrimEnd('\') }
  if ($Cmd -match '--user-data-dir="([^"]+)"') { return $Matches[1].TrimEnd('\') }
  if ($Cmd -match '--user-data-dir=([^"\s]+)') { return $Matches[1].TrimEnd('\') }
  return ''
}

function Select-Istanza($Processi, $PidFinestre) {
  # PidFinestre: processi proprietari delle finestre, dalla piu recente
  $app = @($Processi | Where-Object {
    $_.ExecutablePath -match '\\(WindowsApps|AnthropicClaude)\\' -and $_.CommandLine -notmatch '--type=' })
  foreach ($p in $PidFinestre) {
    $m = $app | Where-Object { $_.ProcessId -eq $p } | Select-Object -First 1
    if ($m) { return Get-CartellaDati $m.CommandLine }
  }
  # Nessuna finestra visibile (app ridotta nell'area di notifica): decide solo se non c'e ambiguita
  $dirs = @($app | ForEach-Object { Get-CartellaDati $_.CommandLine } | Select-Object -Unique)
  if ($dirs.Count -eq 1) { return $dirs[0] }
  return ''
}

function Get-PidFinestre {
  Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Finestre {
  delegate bool Cb(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(Cb c, IntPtr l);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  public static List<uint> Elenco() {
    var r = new List<uint>();
    EnumWindows((h, l) => { if (IsWindowVisible(h) && GetWindowTextLength(h) > 0) {
      uint p; GetWindowThreadProcessId(h, out p); if (!r.Contains(p)) r.Add(p); } return true; }, IntPtr.Zero);
    return r;
  }
}
"@
  return [Finestre]::Elenco()
}

function Get-Argomenti([string]$Dir, [string]$Link) {
  if ($Dir) { return "--user-data-dir=""$Dir"" ""$Link""" }
  return """$Link"""
}

if ($env:CLAUDE_SMISTATORE_TEST) { return }

$finestre = Get-PidFinestre
$processi = Get-CimInstance Win32_Process -Filter "Name LIKE 'claude%'"
$dir = Select-Istanza $processi $finestre
$nome = if ($dir) { Split-Path $dir -Leaf } else { 'principale' }
if ($Prova) { Write-Host "Un link claude:// andrebbe ora all'istanza: $nome"; return }

$link = $env:CLAUDE_SMISTATORE_LINK
$env:CLAUDE_SMISTATORE_LINK = $null
if ($link -notmatch '^claude:[^"\s]*$') { exit 1 }

$exe = @("$env:LOCALAPPDATA\Microsoft\WindowsApps\claude-desktop.exe",
         "$env:LOCALAPPDATA\AnthropicClaude\claude.exe") |
       Where-Object { [IO.File]::Exists($_) } | Select-Object -First 1
# Registro: solo data e istanza. Il link puo contenere codici di accesso e non viene salvato.
$esito = if ($exe) { $nome } else { 'ERRORE: Claude Desktop non trovato' }
Add-Content (Join-Path $PSScriptRoot 'registro.txt') ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $esito)
if (-not $exe) { exit 1 }
Start-Process -FilePath $exe -ArgumentList (Get-Argomenti $dir $link)
'@

function Installa {
  New-Item -ItemType Directory -Force $Cartella | Out-Null
  Set-Content (Join-Path $Cartella 'smista.vbs') $Vbs -Encoding Unicode
  Set-Content (Join-Path $Cartella 'smista.ps1') $Smista -Encoding UTF8
  $cmd = '"{0}\System32\wscript.exe" "{1}\smista.vbs" "%1"' -f $env:SystemRoot, $Cartella

  New-Item "$ProgId\shell\open\command" -Force | Out-Null
  Set-Item $ProgId 'URL:Claude (smistatore)'
  Set-ItemProperty $ProgId 'URL Protocol' ''
  Set-Item "$ProgId\shell\open\command" $cmd
  New-Item "$ProgId\Application" -Force | Out-Null
  Set-ItemProperty "$ProgId\Application" 'ApplicationName' 'Claude Smistatore'

  New-Item "$App\Capabilities\URLAssociations" -Force | Out-Null
  Set-ItemProperty "$App\Capabilities" 'ApplicationName' 'Claude Smistatore'
  Set-ItemProperty "$App\Capabilities" 'ApplicationDescription' 'Apre i link claude:// nella finestra di Claude usata per ultima'
  Set-ItemProperty "$App\Capabilities\URLAssociations" 'claude' 'ClaudeSmistatore.Link'
  if (-not (Test-Path $RegApps)) { New-Item $RegApps | Out-Null }
  Set-ItemProperty $RegApps 'ClaudeSmistatore' 'Software\ClaudeSmistatore\Capabilities'

  Write-Host "Installato in $Cartella" -ForegroundColor Green
  Write-Host 'Ultimo passo: nella finestra Impostazioni, alla voce CLAUDE, scegli "Claude Smistatore".'
  Start-Process 'ms-settings:defaultapps?registeredAppUser=ClaudeSmistatore'
}

function Prova {
  $f = Join-Path $Cartella 'smista.ps1'
  if (-not (Test-Path $f)) { Write-Host 'Prima va installato (scelta 1).'; return }
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $f -Prova
}

function Rimuovi {
  foreach ($k in $ProgId, $App) { if (Test-Path $k) { Remove-Item $k -Recurse -Force } }
  Remove-ItemProperty $RegApps 'ClaudeSmistatore' -ErrorAction SilentlyContinue
  foreach ($n in 'smista.vbs', 'smista.ps1', 'registro.txt') {
    $f = Join-Path $Cartella $n; if (Test-Path $f) { Remove-Item $f -Force } }
  if ((Test-Path $Cartella) -and -not (Get-ChildItem $Cartella -Force)) { Remove-Item $Cartella }
  Write-Host 'Rimosso. Al prossimo link claude:// Windows potrebbe chiederti con quale app aprirlo: scegli Claude.' -ForegroundColor Green
}

if ($env:CLAUDE_SMISTATORE_TEST) { return }
$menu = -not $Azione
if ($menu) {
  Write-Host 'Smistatore link claude://'
  Write-Host '  1 = installa   2 = prova (non apre nulla)   3 = rimuovi'
  $Azione = @{ '1' = 'installa'; '2' = 'prova'; '3' = 'rimuovi' }[(Read-Host 'Scelta').Trim()]
}
try {
  switch ($Azione) { 'installa' { Installa } 'prova' { Prova } 'rimuovi' { Rimuovi } default { Write-Host 'Nessuna azione.' } }
} catch { Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red }
if ($menu) { Read-Host 'Premi Invio per chiudere' | Out-Null }
