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

# Пороговые значения
$TempWarning  = 50  # Предупреждение
$TempCritical = 60  # Критично
$ReadErrLimit = 5   # Максимум ошибок чтения

function Send-Tg($text) {
    try {
        $json = "{""chat_id"":""$($script:TgChatId)"",""text"":""$($text -replace '"','\"')""}"
        [System.IO.File]::WriteAllText("C:\Scripts\tg_tmp.json", $json, $script:utf8)
        curl.exe --silent --proxy $script:Proxy -X POST "https://api.telegram.org/bot$($script:TgToken)/sendMessage" -H "Content-Type: application/json" --data-binary "@C:\Scripts\tg_tmp.json"
    } catch {
        Write-Host "Telegram ошибка: $_"
    }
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
    } catch {
        Write-Host "Email ошибка: $_"
    }
}

# Собираем данные по дискам
$alerts   = @()
$report   = @()
$hasAlert = $false

Get-PhysicalDisk | ForEach-Object {
    $disk = $_
    $rel  = $disk | Get-StorageReliabilityCounter
    $name = $disk.FriendlyName
    $temp = $rel.Temperature
    $readErr = $rel.ReadErrorsTotal
    $health  = $disk.HealthStatus
    $hours   = $rel.PowerOnHours
    $years   = [math]::Round($hours / 8760, 1)

    $status = "OK"
    $diskAlerts = @()

    # Проверка здоровья
    if ($health -ne "Healthy") {
        $diskAlerts += "СТАТУС: $health"
        $hasAlert = $true
    }

    # Проверка температуры
    if ($temp -ge $TempCritical) {
        $diskAlerts += "КРИТИЧЕСКАЯ ТЕМПЕРАТУРА: ${temp}C"
        $hasAlert = $true
        $status = "КРИТИЧНО"
    } elseif ($temp -ge $TempWarning) {
        $diskAlerts += "ВЫСОКАЯ ТЕМПЕРАТУРА: ${temp}C"
        $hasAlert = $true
        $status = "ВНИМАНИЕ"
    }

    # Проверка ошибок чтения
    if ($readErr -gt $ReadErrLimit) {
        $diskAlerts += "ОШИБКИ ЧТЕНИЯ: $readErr"
        $hasAlert = $true
        $status = "ВНИМАНИЕ"
    }

    # Предупреждение о возрасте SSD
    if ($disk.MediaType -eq "SSD" -and $hours -gt 40000) {
        $diskAlerts += "Возраст SSD: $hours ч ($years лет) — рекомендуется замена"
        $hasAlert = $true
        if ($status -eq "OK") { $status = "ВНИМАНИЕ" }
    }

    $tempStr   = if ($temp) { "${temp}C" } else { "н/д" }
    $readErrStr = if ($readErr) { "$readErr" } else { "0" }

    $report += "$name"
    $report += "  Тип: $($disk.MediaType) | Статус: $health | $status"
    $report += "  Температура: $tempStr | Ошибки чтения: $readErrStr"
    $report += "  Время работы: $hours ч ($years лет)"

    if ($diskAlerts.Count -gt 0) {
        $report += "  ПРОБЛЕМЫ:"
        foreach ($a in $diskAlerts) {
            $report += "    ! $a"
            $alerts += "$name — $a"
        }
    }
    $report += ""
}

$date = (Get-Date).ToString("dd.MM.yyyy HH:mm")
$reportText = $report -join "`r`n"

if ($hasAlert) {
    # Есть проблемы — шлём тревогу
    $tgMsg  = "ВНИМАНИЕ! Проблемы с дисками WIN1C`n"
    $tgMsg += "Дата: $date`n`n"
    foreach ($a in $alerts) {
        $tgMsg += "! $a`n"
    }

    $subject  = "[WIN1C] ВНИМАНИЕ — проблемы с дисками $date"
    $emailBody  = "ВНИМАНИЕ! Обнаружены проблемы с дисками сервера WIN1C`r`n"
    $emailBody += "Дата проверки: $date`r`n`r`n"
    $emailBody += "ПРОБЛЕМЫ:`r`n"
    foreach ($a in $alerts) { $emailBody += "  ! $a`r`n" }
    $emailBody += "`r`nПОЛНЫЙ ОТЧЁТ:`r`n" + $reportText

    Send-Tg $tgMsg
    Send-Email $subject $emailBody
    Write-Host "Обнаружены проблемы — уведомления отправлены"
} else {
    # Всё хорошо — только отчёт в Telegram раз в неделю (по воскресеньям)
    if ((Get-Date).DayOfWeek -eq "Sunday") {
        $tgMsg  = "Еженедельный отчёт по дискам WIN1C`n"
        $tgMsg += "Дата: $date`n`n"
        foreach ($line in $report) {
            if ($line) { $tgMsg += "$line`n" }
        }
        Send-Tg $tgMsg
    }
    Write-Host "Все диски в норме"
}
