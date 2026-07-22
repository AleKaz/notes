$script:TgToken  = "8458513987:AAEYGxXf_1YLzyD9KnpNYyOP_ixVOqCJges"
$script:TgChatId = "911868433"
$script:Proxy    = "socks5h://127.0.0.1:12334"
$script:utf8     = New-Object System.Text.UTF8Encoding $false

function Send-Tg($text) {
    $json = "{""chat_id"":""$($script:TgChatId)"",""text"":""$($text -replace '"','\"')""}"
    [System.IO.File]::WriteAllText("C:\Scripts\tg_tmp.json", $json, $script:utf8)
    curl.exe --silent --proxy $script:Proxy -X POST "https://api.telegram.org/bot$($script:TgToken)/sendMessage" -H "Content-Type: application/json" --data-binary "@C:\Scripts\tg_tmp.json"
}

# Подключаемся к NAS
net use \\192.168.1.254\Backups\WIN1C /user:sa "El224032" 2>$null | Out-Null

$job     = Get-WBJob -Previous 1
$nasPath = "\\192.168.1.254\Backups\WIN1C\WindowsImageBackup"
$bakSize = [math]::Round((Get-ChildItem $nasPath -Recurse -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum / 1GB, 2)

$fmt   = "dd.MM.yyyy H:mm"
$cult  = [System.Globalization.CultureInfo]::InvariantCulture
$start = [datetime]::ParseExact($job.StartTime.ToString().Trim(), $fmt, $cult)
$end   = [datetime]::ParseExact($job.EndTime.ToString().Trim(), $fmt, $cult)
$dur   = ($end - $start).ToString("hh\:mm\:ss")

if ($job.HResult -eq 0) {
    $msg  = "Бекап WIN1C завершён успешно\n"
    $msg += "Дата: " + $start.ToString("dd.MM.yyyy") + "\n"
    $msg += "Время: " + $start.ToString("HH:mm") + " - " + $end.ToString("HH:mm") + " (" + $dur + ")\n"
    $msg += "Размер бекапа: " + $bakSize + " ГБ"
} else {
    $msg  = "ОШИБКА бекапа WIN1C\n"
    $msg += "Дата: " + $start.ToString("dd.MM.yyyy HH:mm") + "\n"
    $msg += "Ошибка: " + $job.ErrorDescription
}

Send-Tg $msg
