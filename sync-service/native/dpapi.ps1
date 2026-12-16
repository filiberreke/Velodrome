# Token material arrives over stdin. Only DPAPI ciphertext is written to disk by Node.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security
$scope = [Security.Cryptography.DataProtectionScope]::CurrentUser
$entropy = [Text.Encoding]::UTF8.GetBytes('be.wielerpraat.velodrome.oauth.v1')
$inputBytes = [Convert]::FromBase64String([Console]::In.ReadToEnd())
if ($Operation -eq 'set') {
    $result = [Security.Cryptography.ProtectedData]::Protect($inputBytes, $entropy, $scope)
} else {
    $result = [Security.Cryptography.ProtectedData]::Unprotect($inputBytes, $entropy, $scope)
}
[Console]::Out.Write([Convert]::ToBase64String($result))
