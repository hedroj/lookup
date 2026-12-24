# Builds the web app for a server that is online. Add -Deploy to publish it on Vercel.
#   .\deploy_web.ps1 -ApiUrl https://lookup-api.onrender.com
#   .\deploy_web.ps1 -ApiUrl https://lookup-api.onrender.com -Deploy
param(
    [Parameter(Mandatory = $true)][string]$ApiUrl,
    [string]$Project = 'lookup',
    [switch]$Deploy
)
$ErrorActionPreference = 'Stop'

$ApiUrl = $ApiUrl.TrimEnd('/')
if ($ApiUrl -notmatch '^https://[^/\s]+$') {
    throw 'ApiUrl must look like https://lookup-api.onrender.com'
}

if ($Deploy) {
    # Publishing an app that cannot reach its server, or an open server, helps nobody.
    $health = Invoke-RestMethod "$ApiUrl/health" -TimeoutSec 60
    if (-not $health.ok) { throw "The server at $ApiUrl is not ready." }
    if ($health.PSObject.Properties.Name -contains 'ebay') {
        throw 'Invites are off on that server. Set REQUIRE_INVITES to true first.'
    }
}

$flutter = Get-Command flutter -ErrorAction SilentlyContinue
$flutter = if ($flutter) { $flutter.Source } else { "$env:USERPROFILE\flutter\bin\flutter.bat" }

Push-Location $PSScriptRoot
try {
    & $flutter build web --release "--dart-define=LOOKUP_API_URL=$ApiUrl"
    if ($LASTEXITCODE -ne 0) { throw 'The build failed.' }
    if (-not $Deploy) {
        Write-Host 'Built in app\build\web. Nothing was published.'
        return
    }
    & vercel link --yes --project $Project --cwd build\web
    if ($LASTEXITCODE -ne 0) { throw 'Could not link the Vercel project.' }
    & vercel deploy --prod --yes --cwd build\web
    if ($LASTEXITCODE -ne 0) { throw 'Vercel did not publish the app.' }
}
finally {
    Pop-Location
}
