$ErrorActionPreference='Stop'
$tip='{86598FB9-66A2-463E-B9C2-AEB906D477AD}'
$root="HKLM:\SOFTWARE\Microsoft\CTF\TIP\$tip\LanguageProfile"
$registered=Get-ChildItem "$root\0x00000804" -ErrorAction SilentlyContinue | Select-Object -First 1
if (!$registered) {Get-ChildItem $root -Recurse;throw 'No installed Mandarin WeType profile'}
$method="0804:$tip"+$registered.PSChildName
$list=Get-WinUserLanguageList
$zh=$list | Where-Object LanguageTag -match '^zh'
if (!$zh) {$list.Add('zh-CN'); $zh=$list | Where-Object LanguageTag -match '^zh'}
if (!$zh.InputMethodTips.Contains($method)) {$zh.InputMethodTips.Add($method)}
Set-WinUserLanguageList $list -Force
Set-WinDefaultInputMethodOverride -InputTip "0409:00000409"
Get-WinUserLanguageList | Format-List LanguageTag,InputMethodTips
Get-Process *wetype* -ErrorAction SilentlyContinue | Select Name,MainWindowTitle,Path | Format-Table -Wrap
