# system-monitor-agent

Лёгкий агент системного мониторинга для отправки телеметрии хоста (CPU, RAM, диски, сеть, uptime и состояние батареи) по HTTP/HTTPS `POST` в формате JSON на удалённый сервер.

Репозиторий рассчитан на поддержку нескольких операционных систем: сейчас в наличии скрипт для Windows 7 на PowerShell (с использованием WMI и совместимостью со старыми версиями PowerShell), а в перспективе — добавление скриптов для Linux.

## Структура репозитория

```text
system-monitor-agent/
├── windows/
│   └── monitor.ps1
├── linux/          # в планах: агент мониторинга для Linux
└── README.md
```

## Windows (windows/monitor.ps1)
Скрипт собирает системные метрики через WMI и отправляет JSON-payload с заголовком X-API-Key на указанный $ServerUrl с заданным интервалом.

Собираемые данные
* device — имя компьютера ($env:COMPUTERNAME).

* timestamp — локальное время в формате ISO 8601 (yyyy-MM-ddTHH:mm:sszzz).

* os — название (Caption) и номер сборки (BuildNumber) Windows.

* uptime_seconds — время непрерывной работы системы в секундах.

* cpu.usage_percent — загрузка процессора (LoadPercentage).

* ram — общий, используемый и свободный объём памяти в МБ, а также процент использования.

* battery — наличие батареи (present), заряд (percent), статус (status) и признак зарядки (charging).

* disks — список логических дисков (DriveType=3) с общим и свободным объёмом в ГБ и процентом заполнения.

* network.ip — список IPv4-адресов активных сетевых адаптеров (без 127.0.0.1).

## Настройка
Откройте windows/monitor.ps1 и задайте параметры в блоке # ---------------- CONFIG ----------------:

```PowerShell
$ServerUrl = "[https://udfsoft.com/api/system-monitor](https://udfsoft.com/api/system-monitor)"
$ApiKey = "CHANGE_THIS_SECRET_KEY"

$IntervalSeconds = 60$RequestTimeoutSeconds = 10

$LogFile = "C:\SystemMonitor\monitor.log"
$LogPayloadJson =$true
```
## Запуск и автозагрузка в Windows 7
Ручной запуск из PowerShell:

```PowerShell
powershell.exe -ExecutionPolicy Bypass -File "C:\SystemMonitor\monitor.ps1"
```

Подробная инструкция по настройке автоматического запуска скрипта при старте Windows 7 доступна в статье: [Настраиваем автоматический запуск скрипта при старте Windows 7](https://blog.udfsoft.com/blog/nastraivaem-avtomaticheskiy-zapusk-skripta-pri-starte-windows-7).

## Планы развития
Добавить агент мониторинга для Linux (сбор метрик через /proc, /sys, df, ip и отправка в едином JSON-формате).

Вынести общую документацию по формату JSON-пейлоада и контракту API.
