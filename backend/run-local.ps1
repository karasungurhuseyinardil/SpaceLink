# Runs the SpaceLink website API against the local Supabase stack (npx supabase start).
# Keys are read from `npx supabase status` on every run and passed as environment variables,
# so nothing secret is written to disk.
#
#   powershell -ExecutionPolicy Bypass -File backend\run-local.ps1
#
# API: http://localhost:5090 (Swagger: /swagger). Site: http://localhost:5175, admin: http://localhost:5176.
$ErrorActionPreference = 'Stop'
$repo = Resolve-Path (Join-Path $PSScriptRoot '..')

Push-Location $repo
try {
    $status = @{}
    # Through cmd: the CLI notes stopped optional services on stderr, which PowerShell 5.1 would treat as an error.
    cmd /c "npx supabase status -o env 2>nul" | ForEach-Object {
        $i = $_.IndexOf('=')
        if ($i -gt 0) { $status[$_.Substring(0, $i)] = $_.Substring($i + 1).Trim('"') }
    }
} finally { Pop-Location }
if (-not $status['DB_URL']) { throw 'Local Supabase is not running. Start it with: npx supabase start' }

$db = [Uri]$status['DB_URL']
$user, $password = $db.UserInfo.Split(':', 2)
$env:ConnectionStrings__Database = "Host=$($db.Host);Port=$($db.Port);Database=$($db.AbsolutePath.TrimStart('/'));Username=$user;Password=$password"
$env:Supabase__Url = $status['API_URL']
$env:Supabase__SecretKey = $status['SECRET_KEY']
$env:Supabase__JwtSecret = $status['JWT_SECRET']
$env:ASPNETCORE_ENVIRONMENT = 'Development'

dotnet run --project (Join-Path $repo 'backend\src\SpaceLink.API') --launch-profile http
