$script:TgToken  = "8458513987:AAEYGxXf_1YLzyD9KnpNYyOP_ixVOqCJges"
$script:TgChatId = "911868433"
$script:Proxy    = "socks5h://127.0.0.1:12334"
$script:utf8     = New-Object System.Text.UTF8Encoding $false
$script:SmtpServer = "smtp.beget.com"
$script:SmtpPort   = 25
$script:SmtpFrom   = "scan@chelza.ru"
$script:SmtpTo     = "info224032@mail.ru"
$script:SmtpUser   = "scan@chelza.ru"
$script:SmtpPass   = "cX5g5BO*F&t3"
$script:Smartctl   = "C:\Program Files\smartmontools\bin\smartctl.exe"

$TempWarning  = 50
$TempCritical = 60
$WearWarning  = 20
$WearCritical = 10

function Send-Tg($text) {
    try {
        $json = "{""chat_id"":""$($script:TgChatId)"",""text"":""$($text -replace '"','\"')""}"
        [System.IO.File]::WriteAllText("C:\Scripts\tg_tmp.json", $json, $script:utf8)
        curl.exe --silent --proxy $script:Proxy -X POST "https://api.telegram.org/bot$($script:TgToken)/sendMessage" -H "Content-Type: application/json" --data-binary "@C:\Scripts\tg_tmp.json"
    } catch { Write-Host "Telegram error: $_" }
}

function Send-Email($subject, $body) {
    try {
        $smtp = New-Object System.Net.Mail.SmtpClient($script:SmtpServer, $script:SmtpPort)
        $smtp.EnableSsl = $false
        $smtp.Credentials = New-Object System.Net.NetworkCredential($script:SmtpUser, $script:SmtpPass)
        $mail = New-Object System.Net.Mail.MailMessage
        $mail.From = $script:SmtpFrom
        $mail.To.Add($script:SmtpTo)
        $mail.Subject = $subject
        $mail.Body = $body
        $mail.BodyEncoding = [System.Text.Encoding]::UTF8
        $mail.SubjectEncoding = [System.Text.Encoding]::UTF8
        $smtp.Send($mail)
    } catch { Write-Host "Email error: $_" }
}

# Получить VALUE (4-е числовое поле) из строки SMART
function Get-SmartValue($lines, $id) {
    $line = $lines | Where-Object { $_ -match "^\s*$id\s" } | Select-Object -First 1
    if ($line -match "^\s*\d+\s+\S+\s+\S+\s+(\d+)") { return [int]$matches[1] }
    return $null
}

# Получить RAW (последнее поле) из строки SMART
function Get-SmartRaw($lines, $id) {
    $line = $lines | Where-Object { $_ -match "^\s*$id\s" } | Select-Object -First 1
    if ($line -match "(\d+)\s*$") { return [int]$matches[1] }
    return $null
}

$devices  = @("/dev/sda", "/dev/sdb", "/dev/sdc")
$alerts   = @()
$report   = @()
$hasAlert = $false
$date     = (Get-Date).ToString("dd.MM.yyyy HH:mm")

foreach ($dev in $devices) {
    $raw = & $script:Smartctl -a $dev 2>$null
    if (-not $raw) { continue }

    $model   = ($raw | Select-String "Device Model" | Select-Object -First 1) -replace ".*:\s*",""
    $health  = if ($raw | Select-String "PASSED") { "PASSED" } else { "FAILED" }
    $hours   = Get-SmartRaw $raw "9"
    $temp    = Get-SmartRaw $raw "194"
    if (-not $temp) { $temp = Get-SmartRaw $raw "190" }
    $realloc = Get-SmartRaw $raw "5"

    # Износ: Samsung 177 — берём VALUE; Kingston 231 — берём RAW
    $wearLeft = $null
    $wear177value = Get-SmartValue $raw "177"
    $wear231raw   = Get-SmartRaw   $raw "231"
    if ($wear177value -ne $null) { $wearLeft = $wear177value }
    elseif ($wear231raw -ne $null) { $wearLeft = $wear231raw }

    $years      = [math]::Round($hours / 8760, 1)
    $diskAlerts = @()
    $status     = "OK"

    if ($health -ne "PASSED") {
        $diskAlerts += "HEALTH: $health"
        $hasAlert = $true
        $status = "КРИТИЧНО"
    }

    if ($temp -ge $TempCritical) {
        $diskAlerts += "КРИТИЧЕСКАЯ ТЕМПЕРАТУРА: ${temp}C"
        $hasAlert = $true
        $status = "КРИТИЧНО"
    } elseif ($temp -ge $TempWarning) {
        $diskAlerts += "ВЫСОКАЯ ТЕМПЕРАТУРА: ${temp}C"
        $hasAlert = $true
        if ($status -eq "OK") { $status = "ВНИМАНИЕ" }
    }

    if ($wearLeft -ne $null) {
        if ($wearLeft -le $WearCritical) {
            $diskAlerts += "КРИТИЧЕСКИЙ ИЗНОС: осталось ${wearLeft}%"
            $hasAlert = $true
            $status = "КРИТИЧНО"
        } elseif ($wearLeft -le $WearWarning) {
            $diskAlerts += "Износ: осталось ${wearLeft}% ресурса"
            $hasAlert = $true
            if ($status -eq "OK") { $status = "ВНИМАНИЕ" }
        }
    }

    if ($realloc -gt 0) {
        $diskAlerts += "Переназначенных секторов: $realloc"
        $hasAlert = $true
        if ($status -eq "OK") { $status = "ВНИМАНИЕ" }
    }

    $tempStr = if ($temp) { "${temp}C" } else { "n/a" }
    $wearStr = if ($wearLeft -ne $null) { "осталось ${wearLeft}%" } else { "n/a" }

    $report += "$model ($dev)"
    $report += "  Статус: $health | $status"
    $report += "  Температура: $tempStr | Износ: $wearStr"
    $report += "  Часов работы: $hours ($years лет)"

    if ($diskAlerts.Count -gt 0) {
        $report += "  ПРОБЛЕМЫ:"
        foreach ($a in $diskAlerts) {
            $report += "    ! $a"
            $alerts += "$model — $a"
        }
    }
    $report += ""
}

$reportText = $report -join "`r`n"

if ($hasAlert) {
    $tgMsg  = "ВНИМАНИЕ! Проблемы с дисками WIN1C\n"
    $tgMsg += "Дата: $date\n\n"
    foreach ($a in $alerts) { $tgMsg += "! $a\n" }

    $subject   = "[WIN1C] ВНИМАНИЕ — проблемы с дисками $date"
    $emailBody = "ВНИМАНИЕ! Проблемы с дисками сервера WIN1C`r`n"
    $emailBody += "Дата: $date`r`n`r`nПРОБЛЕМЫ:`r`n"
    foreach ($a in $alerts) { $emailBody += "  ! $a`r`n" }
    $emailBody += "`r`nПОЛНЫЙ ОТЧЁТ:`r`n" + $reportText

    Send-Tg $tgMsg
    Send-Email $subject $emailBody
    Write-Host "Обнаружены проблемы — уведомления отправлены"
} else {
    if ((Get-Date).DayOfWeek -eq "Sunday") {
        $tgMsg  = "Еженедельный отчёт по дискам WIN1C\n"
        $tgMsg += "Дата: $date\n\n"
        foreach ($line in $report) { if ($line) { $tgMsg += "$line\n" } }
        Send-Tg $tgMsg
    }
    Write-Host "Все диски в норме"
}
