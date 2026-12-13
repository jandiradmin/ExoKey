# Typing test inside Windows: opens Notepad, presses physical keys (scan codes) like a person, prints what Notepad shows.
# Usage (from the Mac): windows/test/run.sh "ghbdtn vbh " en
param([string]$keys = "ghbdtn vbh ", [string]$lang = "en", [int]$delay = 60)
Add-Type -AssemblyName UIAutomationClient
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class K {
  [StructLayout(LayoutKind.Sequential)] public struct KI { public ushort vk, scan; public uint flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Sequential)] public struct MI { public int dx, dy; public uint data, flags, time; public IntPtr extra; }
  [StructLayout(LayoutKind.Explicit)] public struct U { [FieldOffset(0)] public MI m; [FieldOffset(0)] public KI k; }
  [StructLayout(LayoutKind.Sequential)] public struct IN { public uint type; public U u; }
  [DllImport("user32.dll")] public static extern uint SendInput(uint n, IN[] i, int size);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr LoadKeyboardLayout(string id, uint flags);
  public static void ScanX(ushort sc, bool up) {
    var i = new IN[1]; i[0].type = 1; i[0].u.k.scan = sc; i[0].u.k.flags = 8u | 1u | (up ? 2u : 0u);
    SendInput(1, i, Marshal.SizeOf(typeof(IN)));
  }
  public static void Scan(ushort sc, bool up) {
    var i = new IN[1]; i[0].type = 1; i[0].u.k.scan = sc; i[0].u.k.flags = 8u | (up ? 2u : 0u);
    SendInput(1, i, Marshal.SizeOf(typeof(IN)));
  }
}
"@
# US key positions → scan codes
$map = @{}
$rows = @(@("qwertyuiop[]", 0x10), @("asdfghjkl;'", 0x1E), @("zxcvbnm,./", 0x2C), @("1234567890-=", 0x02))
foreach ($r in $rows) { for ($i = 0; $i -lt $r[0].Length; $i++) { $map[[string]$r[0][$i]] = $r[1] + $i } }
$map["``"] = 0x29; $map[" "] = 0x39
$shifted = @{ "{" = "["; "}" = "]"; ":" = ";"; '"' = "'"; "<" = ","; ">" = "."; "?" = "/"; "~" = "``" }

$p = Start-Process notepad -PassThru
Start-Sleep -Milliseconds 1500
$h = (Get-Process -Id $p.Id).MainWindowHandle
if ($h -eq 0) { $h = [K]::GetForegroundWindow() }
[K]::SetForegroundWindow($h) | Out-Null
Start-Sleep -Milliseconds 400
# Notepad restores the last session: select all and erase (Ctrl+A, Delete)
[K]::Scan(0x1D, $false); [K]::Scan(0x1E, $false); [K]::Scan(0x1E, $true); [K]::Scan(0x1D, $true)
[K]::ScanX(0x53, $false); [K]::ScanX(0x53, $true)
Start-Sleep -Milliseconds 200
$ids = @{ en = "00000409"; ru = "00000419"; uk = "00020422" }
$hkl = [K]::LoadKeyboardLayout($ids[$lang], 1)
[K]::PostMessage([K]::GetForegroundWindow(), 0x50, [IntPtr]::Zero, $hkl) | Out-Null
Start-Sleep -Milliseconds 400
$tokens = [regex]::Matches($keys, '\{[A-Z]+\}|.') | ForEach-Object { $_.Value }
foreach ($c in $tokens) {
  $shift = $false
  if ($c -eq "{UNDO}" -or $c -eq "{CONV}") {
    $k2 = if ($c -eq "{UNDO}") { 0x2C } else { 0x2D }
    [K]::Scan(0x1D, $false); [K]::Scan(0x38, $false); [K]::Scan($k2, $false); [K]::Scan($k2, $true); [K]::Scan(0x38, $true); [K]::Scan(0x1D, $true)
    Start-Sleep -Milliseconds 300; continue
  }
  if ($c -eq "{TAB}") { [K]::Scan(0x0F, $false); [K]::Scan(0x0F, $true); Start-Sleep -Milliseconds 300; continue }
  if ($c -eq "{BS}") { [K]::Scan(0x0E, $false); [K]::Scan(0x0E, $true); Start-Sleep -Milliseconds $delay; continue }
  if ($shifted.ContainsKey($c)) { $c = $shifted[$c]; $shift = $true }
  elseif ($c -cmatch '[A-Z]') { $c = $c.ToLower(); $shift = $true }
  $sc = $map[$c]
  if ($null -eq $sc) { continue }
  if ($shift) { [K]::Scan(0x2A, $false) }
  [K]::Scan([uint16]$sc, $false); [K]::Scan([uint16]$sc, $true)
  if ($shift) { [K]::Scan(0x2A, $true) }
  Start-Sleep -Milliseconds $delay
}
Start-Sleep -Milliseconds 700
$e = [System.Windows.Automation.AutomationElement]::FocusedElement
$tp = $null
if ($e.TryGetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern, [ref]$tp)) { $text = $tp.DocumentRange.GetText(-1) }
else { $vp = $null; if ($e.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) { $text = $vp.Current.Value } }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Write-Output "RESULT[$text]"
Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
Get-Process notepad -ErrorAction SilentlyContinue | Stop-Process -Force
