# Run from PowerShell with .\tool\build_android_release.ps1
param([ValidateRange(1, 2100000000)][int]$BuildNumber)
$ErrorActionPreference = 'Stop'
$previousJava = $env:JAVA_HOME
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    $flutter = '.\.tooling\flutter\bin\flutter.bat'
    $jdk = "$env:ProgramFiles\Android\Android Studio\jbr"
    if (Test-Path "$jdk\bin\jarsigner.exe") { $env:JAVA_HOME = $jdk }
    foreach ($file in @($flutter, 'android/key.properties', "$env:JAVA_HOME\bin\jarsigner.exe", "$env:JAVA_HOME\bin\keytool.exe")) {
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Falta $file" }
    }
    if (Get-ChildItem Env: | Where-Object Name -in @('CM_KEYSTORE_PATH','CM_KEYSTORE_PASSWORD','CM_KEY_ALIAS','CM_KEY_PASSWORD')) {
        throw 'Hay variables de firma de Codemagic activas. Usa una consola local sin esas variables.'
    }
    $buildArgs = @('build', 'appbundle', '--release', '--no-pub')
    if ($PSBoundParameters.ContainsKey('BuildNumber')) {
        $buildArgs += "--build-number=$BuildNumber"
    }
    & $flutter @buildArgs
    if ($LASTEXITCODE -ne 0) { throw 'Fallo al compilar el AAB.' }
    $bundle = (Resolve-Path 'build/app/outputs/bundle/release/app-release.aab').Path
    $verification = & "$env:JAVA_HOME\bin\jarsigner.exe" '-J-Duser.language=en' -verify $bundle
    if ($LASTEXITCODE -ne 0 -or !($verification -match '^\s*jar verified\.') -or ($verification -match 'unsigned entries')) {
        throw 'No se pudo verificar la firma completa del AAB.'
    }
    # Public SHA-256 fingerprint of the Animal Record upload certificate.
    $expected = 'B1:58:AC:55:47:3F:B7:F0:46:0C:A0:84:C8:31:05:C1:29:70:2B:87:56:9C:FF:E1:40:6C:7B:C4:DC:C7:69:E1'
    $cert = & "$env:JAVA_HOME\bin\keytool.exe" '-J-Duser.language=en' -printcert -jarfile $bundle
    if ($LASTEXITCODE -ne 0 -or !($cert -match "SHA256:\s*$expected")) {
        throw 'El certificado de subida no coincide con el de Animal Record.'
    }
    Write-Output "Firma de Animal Record verificada. Archivo local: $bundle"
    Get-FileHash -LiteralPath $bundle -Algorithm SHA256 | Select-Object -ExpandProperty Hash
} finally {
    $env:JAVA_HOME = $previousJava
    Pop-Location
}
