$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {throw 'Requires GitHub hosted VM'}
$dir = "$env:RUNNER_TEMP/cable"
$pkg = "$env:RUNNER_TEMP/cable.zip"
$wdk = "$env:RUNNER_TEMP/wdk.zip"
Invoke-WebRequest https://download.vb-audio.com/Download_CABLE/VBCABLE_Driver_Pack45.zip -OutFile $pkg
if ((Get-FileHash $pkg).Hash -ne 'b950e39f01af1d04ea623c8f6d8eb9b6ea5c477c637295fabf20631c85116bfb') {throw 'Unexpected audio fixture'}
Expand-Archive $pkg $dir
$signed = Get-AuthenticodeSignature "$dir/vbaudio_cable64_win10.cat"
if ($signed.Status -ne 'Valid') {throw "Audio driver signature: $($signed.Status)"}
$v='10.0.26100.6584'
curl.exe -fsSL "https://api.nuget.org/v3-flatcontainer/microsoft.windows.wdk.x64/$v/microsoft.windows.wdk.x64.$v.nupkg" -o $wdk
python -c 'import zipfile,sys,pathlib; z=zipfile.ZipFile(sys.argv[1]); pathlib.Path(sys.argv[2]).write_bytes(z.read(next(n for n in z.namelist() if n.endswith("/x64/devcon.exe"))))' $wdk "$dir/devcon.exe"
$tool = Get-AuthenticodeSignature "$dir/devcon.exe"
Write-Output "WDK signature $($tool.Status) $($tool.SignerCertificate.Subject); VB-CABLE catalog $($signed.Status) $($signed.SignerCertificate.Subject)"
if ($tool.Status -ne 'Valid' -or $tool.SignerCertificate.Subject -notmatch 'Microsoft') {throw 'Unexpected WDK signature'}
foreach ($s in 'AudioEndpointBuilder','Audiosrv') {Set-Service $s -StartupType Manual; Start-Service $s}
$inf = Join-Path $dir vbMmeCable64_win10.inf
pnputil /add-driver $inf
& "$dir/devcon.exe" install $inf VBAudioVACWDM
Write-Output "devcon result $LASTEXITCODE"
pnputil /scan-devices
Start-Sleep 5
Get-PnpDevice -Class MEDIA,AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue | Select Status,Class,FriendlyName,InstanceId | Format-Table -Wrap
if (-not (Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue | Where-Object FriendlyName -match CABLE)) {
    Get-Content "$env:windir/inf/setupapi.dev.log" -Tail 90
    throw 'VB-CABLE endpoints missing'
}
$privacy='SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone'
foreach ($k in "HKLM:\$privacy","HKCU:\$privacy","HKCU:\$privacy\NonPackaged") {
    New-Item $k -Force | Out-Null
    New-ItemProperty $k -Name Value -Value Allow -PropertyType String -Force | Out-Null
}
exit 0
