$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error "Для установки в систему необходим запуск от имени администратора."
    exit 1
}

if (!(Get-Command python -ErrorAction SilentlyContinue)) {
    Write-Error "Python не найден"
    Write-Host "Хотите установить Python 3.14 сейчас?" -ForegroundColor Yellow

    do {
        $choice = Read-Host "Установить Python? (Y/N)"
    } while ($choice -notmatch '^[YyNn]$')

    if ($choice -in @('Y', 'y')) {
        Write-Host "Установка Python через winget..."
        winget install -e --id Python.Python.3.14 --scope machine
        
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
        if (Get-Command python -ErrorAction SilentlyContinue) {
            Write-Host "Python успешно установлен и доступен." -ForegroundColor Green
        } else {
            Write-Warning "Python установлен, но не обнаружен в PATH текущей сессии. Возможно, потребуется перезапуск терминала."
        }
    } else {
        Write-Host "Установка отменена." -ForegroundColor Red
        exit 1
    }
}

python -m pip install pyinstaller customtkinter bleak sounddevice numpy pywin32 pillow

$buildDir = "build_temp"
if (Test-Path $buildDir) {
    Remove-Item $buildDir -Recurse -Force
}
New-Item -ItemType Directory -Path $buildDir | Out-Null

Copy-Item "icon.ico" -Destination $buildDir -ErrorAction SilentlyContinue
Copy-Item "main.py" -Destination $buildDir
if (Test-Path "src") {
    Copy-Item "src" -Destination $buildDir -Recurse -ErrorAction SilentlyContinue
}

Set-Location $buildDir

$pyinstallerArgs = @(
    "main.py",
    "-n", "Lotus Lantern",
    "-F",
    "--add-data", "icon.ico;.",
    "-i", "icon.ico",
    "--hidden-import", "customtkinter",
    "--hidden-import", "bleak",
    "--hidden-import", "bleak.backends.winrt",
    "--hidden-import", "sounddevice",
    "--hidden-import", "numpy",
    "--hidden-import", "win32api",
    "--hidden-import", "win32con",
    "--hidden-import", "win32gui",
    "--hidden-import", "pywin32",
    "--hidden-import", "ctypes",
    "--hidden-import", "asyncio",
    "--hidden-import", "tkinter",
    "--hidden-import", "PIL",
    "--noconsole",
    "--clean"
)

python -m PyInstaller @pyinstallerArgs

Set-Location ..

$distPath = Join-Path $buildDir "dist"
if (Test-Path $distPath) {
    $outputDir = "Lotus_Lantern_Installer"
    if (Test-Path $outputDir) {
        Remove-Item $outputDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $outputDir | Out-Null
    
    Copy-Item (Join-Path $distPath "Lotus Lantern.exe") -Destination $outputDir
    
    Write-Host "Настройка системных зависимостей для Lotus Lantern..."
    Write-Host

    Write-Host "Проверка Visual C++ Redistributable..."
    if (-not (Test-Path "$env:SystemRoot\System32\vcruntime140.dll")) {
        Write-Host "Установка Visual C++ Redistributable..."

        $vcUrl  = 'https://aka.ms/vs/17/release/vc_redist.x64.exe'
        $vcPath = Join-Path $env:TEMP 'vc_redist.x64.exe'

        Invoke-WebRequest -Uri $vcUrl -OutFile $vcPath
        $p = Start-Process -FilePath $vcPath -ArgumentList '/install', '/quiet', '/norestart' -Wait -PassThru
        if ($p.ExitCode -ne 0) {
            Write-Host "Установщик VC++ завершился с кодом $($p.ExitCode)." -ForegroundColor Red
        }

        Remove-Item $vcPath -ErrorAction SilentlyContinue
        Write-Host "Visual C++ Redistributable установлен."
    } else {
        Write-Host "Visual C++ Redistributable уже установлен."
    }

    Write-Host
    Write-Host "Проверка и запуск службы Bluetooth..."
    sc.exe config bthserv start= auto | Out-Null
    net.exe start bthserv 2>&1 | Out-Null

    Write-Host
    Write-Host "Сборка и настройка завершены!"
    Write-Host "Исполняемый файл: $outputDir\Lotus Lantern.exe"
    Write-Host "Примечание: для корректной работы Bluetooth и аудио может потребоваться перезагрузка компьютера."
    Write-Host
    Read-Host "Нажмите Enter для завершения..."
    
    $readme = @"
# Lotus Lantern

Приложение для управления LED-лентой по Bluetooth (ELK-BLEDOM / ELK-BLEDOB).

## Системные зависимости
Все необходимые системные компоненты (Visual C++ Redistributable и служба Bluetooth)
уже были проверены и настроены скриптом сборки build.ps1.

## Запуск
1. Запустите Lotus Lantern.exe.
2. Если Bluetooth или музыкальный режим не работают, перезагрузите компьютер.

## Требования
- Windows 10 / 11
- Bluetooth-адаптер с поддержкой BLE
- Для музыкального режима: включённый "Стерео микшер" (Stereo Mix) или loopback-устройство

## Решение проблем
Если лента не отвечает:
1. Убедитесь, что Bluetooth включён в Windows.
2. Проверьте, что лента не подключена к телефону или другому приложению.
3. Проверьте логи в %APPDATA%\Lotus Lantern\app.log.

Если не работает музыкальный режим:
1. Откройте настройки звука (Win+R -> mmsys.cpl -> вкладка "Запись").
2. Включите "Стерео микшер" (Stereo Mix) или устройство захвата системного звука.

(c) 2025 Likijihy
"@
    $readme | Out-File (Join-Path $outputDir "README.txt") -Encoding utf8
    
    Write-Host "Сборка успешно завершена!"
    Write-Host "Готовые файлы находятся в папке: $outputDir"
} else {
    Write-Error "Сборка не удалась. Проверьте логи в папке $buildDir"
}

if (Test-Path $buildDir) {
    Remove-Item $buildDir -Recurse -Force
}
