# Gắn MCP server nmemo vào chat của app Claude desktop (Windows).
# Chạy: powershell -ExecutionPolicy Bypass -File D:\dev\nmemo\bin\install-desktop.ps1
# Chỉ thêm/ghi đè khối "nmemo" trong mcpServers; các server khác giữ nguyên, có file .bak để lùi lại.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'nmemo'

# 1. Tìm Python thật (bỏ qua alias rỗng của Store không chạy được)
$py = $null
foreach ($name in 'python3.13', 'python3', 'python', 'py') {
    $cmd = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) { continue }
    try {
        $v = & $cmd.Source -c "import sys, sqlite3; print(sys.version_info >= (3, 9))" 2>$null
        if ($v -eq 'True') { $py = $cmd.Source; break }
    } catch { }
}
if (-not $py) { throw 'Không tìm thấy Python >= 3.9 chạy được.' }
Write-Host "Python: $py"

# 2. Thử server MCP bắt tay trước khi ghi config
$init = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"install","version":"1"}}}'
$out = $init | & $py $script mcp 2>&1 | Select-Object -First 1
if ("$out" -notmatch '"serverInfo"') { throw "MCP server không khởi động được: $out" }
Write-Host 'MCP server: oke'

# 3. Ghi vào mọi file config app có thể đọc.
# Bản app mới giữ dữ liệu ở %LOCALAPPDATA%\Claude-Data\claude_<id>\ (README.txt trong đó gọi
# %APPDATA%\Claude là "file cũ"). Đứng đầu danh sách vì khi chưa file nào tồn tại, script tạo $targets[0].
$dataDirs = @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Claude-Data') -Directory -Filter 'claude_*' -ErrorAction SilentlyContinue)
$targets = @($dataDirs | ForEach-Object { Join-Path $_.FullName 'claude_desktop_config.json' }) + @(
    (Join-Path $env:APPDATA 'Claude\claude_desktop_config.json'),
    (Join-Path $env:LOCALAPPDATA 'Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\Claude\claude_desktop_config.json')
)
$existing = @($targets | Where-Object { Test-Path $_ })
if ($existing.Count -eq 0) { $existing = @($targets[0]) }

$entry = [pscustomobject]@{ command = $py; args = @($script, 'mcp') }
$utf8 = New-Object System.Text.UTF8Encoding($false)
foreach ($f in $existing) {
    if (Test-Path $f) {
        Copy-Item $f "$f.bak" -Force
        $raw = [IO.File]::ReadAllText($f)
        $cfg = if ($raw.Trim()) { $raw | ConvertFrom-Json } else { [pscustomobject]@{} }
    } else {
        New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null
        $cfg = [pscustomobject]@{}
    }
    if (-not $cfg.PSObject.Properties['mcpServers']) {
        $cfg | Add-Member -NotePropertyName mcpServers -NotePropertyValue ([pscustomobject]@{})
    }
    $cfg.mcpServers | Add-Member -NotePropertyName nmemo -NotePropertyValue $entry -Force
    [IO.File]::WriteAllText($f, ($cfg | ConvertTo-Json -Depth 32), $utf8)
    Write-Host "Đã ghi: $f"
}
Write-Host ''
Write-Host 'Xong. Thoát hẳn app Claude (cả icon dưới khay hệ thống) rồi mở lại.'
