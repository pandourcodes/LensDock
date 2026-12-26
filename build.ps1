#requires -Version 7.4
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$hasKey = Test-Path build/private.pk8
$hasCertificate = Test-Path build/signing.der
if ($hasKey -ne $hasCertificate) {
 throw 'Incomplete signing pair. Restore both original files before rebuilding.'
}
if (!$hasKey) {
 Write-Host 'Creating a local Android signing pair. Back it up privately before installing.'
 $r=[Security.Cryptography.RSA]::Create(2048)
 $req=[System.Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=LensDock USB Personal',$r,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
 $cert=$req.CreateSelfSigned([datetimeoffset]::UtcNow.AddDays(-1),[datetimeoffset]::UtcNow.AddYears(15))
 [IO.File]::WriteAllBytes("$pwd\build\signing.der",$cert.RawData)
 [IO.File]::WriteAllBytes("$pwd\build\private.pk8",$r.ExportPkcs8PrivateKey())
 $r.Dispose();$cert.Dispose()
}
node build/package.js
if($LASTEXITCODE){throw 'Build failed'}

node test/verify.js
if ($LASTEXITCODE) { throw 'APK verification failed' }
