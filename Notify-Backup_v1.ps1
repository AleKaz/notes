$script:TgToken  = "8458513987:AAEYGxXf_1YLzyD9KnpNYyOP_ixVOqCJges"
$script:TgChatId = "911868433"
$script:Proxy    = "socks5h://127.0.0.1:12334"
$script:utf8     = New-Object System.Text.UTF8Encoding $false

# Email настройки
$script:SmtpServer = "smtp.beget.com"
$script:SmtpPort   = 465
$script:SmtpFrom   = "scan@chelza.ru"
$script:SmtpTo     = "info224032@mail.ru"
$script:SmtpUser   = "scan@chelza.ru"
$script:SmtpPass   = "cX5g5BO*F&t3"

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
        $smtp.EnableSsl = $true
        $smtp.Credentials = New-Object System.Net.NetworkCredential($script:SmtpUser, $script:SmtpPass)

        $mail = New-Object System.Net.Mail.MailMessage
        $mail.From = $script:SmtpFrom
        $mail.To.Add($script:SmtpTo)
        $mail.Subject = $subject
        $mail.Body = $body
        $mail.BodyEncoding = [System.Text.Encoding]::UTF8
        $mail.SubjectEncoding = [System.Text.Encoding]::UTF8

        $smtp.Send($mail)
        Write-Host "Email отправлен успешно"
    } catch {
        Write-Host "Email ошибка: $_"
    }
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
    $tgMsg  = "Бекап WIN1C завершён успешно\n"
    $tgMsg += "Дата: " + $start.ToString("dd.MM.yyyy") + "\n"
    $tgMsg += "Время: " + $start.ToString("HH:mm") + " - " + $end.ToString("HH:mm") + " (" + $dur + ")\n"
    $tgMsg += "Размер бекапа: " + $bakSize + " ГБ"

    $subject = "[WIN1C] Бекап завершён успешно " + $start.ToString("dd.MM.yyyy")
    $emailBody  = "Бекап сервера WIN1C завершён успешно.`r`n`r`n"
    $emailBody += "Дата: " + $start.ToString("dd.MM.yyyy") + "`r`n"
    $emailBody += "Время: " + $start.ToString("HH:mm") + " - " + $end.ToString("HH:mm") + "`r`n"
    $emailBody += "Длительность: " + $dur + "`r`n"
    $emailBody += "Размер бекапа: " + $bakSize + " ГБ`r`n"
    $emailBody += "Цель: \\192.168.1.254\Backups\WIN1C"
} else {
    $tgMsg  = "ОШИБКА бекапа WIN1C\n"
    $tgMsg += "Дата: " + $start.ToString("dd.MM.yyyy HH:mm") + "\n"
    $tgMsg += "Ошибка: " + $job.ErrorDescription

    $subject = "[WIN1C] ОШИБКА бекапа " + $start.ToString("dd.MM.yyyy")
    $emailBody  = "ОШИБКА при выполнении бекапа сервера WIN1C!`r`n`r`n"
    $emailBody += "Дата: " + $start.ToString("dd.MM.yyyy HH:mm") + "`r`n"
    $emailBody += "Длительность: " + $dur + "`r`n"
    $emailBody += "Ошибка: " + $job.ErrorDescription + "`r`n"
    $emailBody += "HResult: 0x" + $job.HResult
}

Send-Tg $tgMsg
Send-Email $subject $emailBody
