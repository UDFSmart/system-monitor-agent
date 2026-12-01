## Установка
Шаг 1. Проверяем Python 3
Открой терминал Ubuntu:

```bash
python3 --version
curl --version
```

Если curl отсутствует:
```bash
sudo apt update
sudo apt install curl
```

В текущей версии скрипта отправка выполняется встроенным модулем Python urllib, поэтому curl фактически не требуется. Это дополнительная проверка, а не обязательная установка.
Шаг 2. Создаём папку
```bash
sudo mkdir -p /opt/system-monitor
sudo mkdir -p /var/log/system-monitor
```

Шаг 3. Копируем скрипт
Скачай файл и помести его в /opt/system-monitor/.

Затем:
```bash
sudo cp ~/Downloads/ubuntu_system_monitor.py /opt/system-monitor/monitor.py
sudo chmod +x /opt/system-monitor/monitor.py
```

Если файл скачался в другое место, скорректируй путь в команде cp.
Шаг 4. Настраиваем конфигурацию
Открой файл:
```bash
sudo nano /opt/system-monitor/monitor.py
```

В начале файла находится конфигурация:

```python
SERVER_URL = "https://smart.udfsoft.com/api/v1/devices/commands/INFO"
API_KEY = "xxxxxxxxxx"
DEVICE_ID = "xxxx-xxxx-xxxx-xxxx-xxxx"
PLATFORM = "linux"
INTERVAL_SECONDS = 60
REQUEST_TIMEOUT_SECONDS = 10
LOG_FILE = "/var/log/system-monitor/monitor.log"
LOG_PAYLOAD_JSON = False
```


Измени API_KEY и DEVICE_ID на свои значения.

| Параметр                | Значение                        |
|-------------------------|---------------------------------|
| SERVER_URL              |	URL твоего сервера              |
| API_KEY                 |	Ключ API                        |
| DEVICE_ID               |	ID устройства                   |
| PLATFORM                |	linux                           |
| INTERVAL_SECONDS        | Интервал отправки, 60 секунд    |
| REQUEST_TIMEOUT_SECONDS |	Таймаут запроса, 10 секунд      |
| LOG_PAYLOAD_JSON        |	Записывать JSON в лог или нет   |

Сохранение в Nano: Ctrl+O → Enter → Ctrl+X.

## Проверяем запуск вручную
Запускаем:
sudo python3 /opt/system-monitor/monitor.py


Оставь его работающим несколько секунд.

В другом терминале проверяем лог:
sudo tail -f /var/log/system-monitor/monitor.log


При успешной отправке должно быть примерно так:
```
2026-12-01 21:40:00 Monitor started
2026-12-01 21:40:01 Data sent successfully. HTTP 200 (bytes: 512)
2026-12-01 21:41:01 Data sent successfully. HTTP 200 (bytes: 510)
```

Если сервер возвращает HTTP 200, значит данные приняты сервером.

Остановить тест: Ctrl+C.

## Автоматический запуск при включении Ubuntu

Создаём службу:

```bash
sudo nano /etc/systemd/system/system-monitor.service
```

Вставляем:
```
[Unit]
Description=System Monitor
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 /opt/system-monitor/monitor.py
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

Сохраняем.

Активируем:
```bash
sudo systemctl daemon-reload
sudo systemctl enable system-monitor
sudo systemctl start system-monitor
```

Теперь монитор запускается автоматически при загрузке Ubuntu.

## Управление монитором
| Действие                     | Команда                                         |
|------------------------------|-------------------------------------------------|
| Запустить	                   | sudo systemctl start system-monitor             |
| Остановить	                 | sudo systemctl stop system-monitor              |
| Перезапустить	               | sudo systemctl restart system-monitor           |
| Проверить статус	           | sudo systemctl status system-monitor            |
| Отключить автозапуск	       | sudo systemctl disable system-monitor           |
| Включить автозапуск	         | sudo systemctl enable system-monitor            |
| Смотреть лог скрипта	       | sudo tail -f /var/log/system-monitor/monitor.log|
| Смотреть лог службы	         | sudo journalctl -u system-monitor -f            |


## Формат JSON который отправляется на сервер

```json
{
  "device": "ubuntu-pc",
  "timestamp": "2026-12-01T21:40:00+02:00",
  "os": {
    "name": "Ubuntu 24.04.3 LTS",
    "build": "6.8.0-..."
  },
  "uptime_seconds": 86400,
  "cpu": {
    "usage_percent": 12.5
  },
  "ram": {
    "total_mb": 15900,
    "used_mb": 8200,
    "free_mb": 7700,
    "usage_percent": 51.57
  },
  "battery": {
    "present": true,
    "percent": 82,
    "status": "discharging",
    "charging": false
  },
  "disks": [
    {
      "drive": "/",
      "total_gb": 100,
      "free_gb": 40,
      "used_percent": 60
    }
  ],
  "network": {
    "ip": [
      "192.168.0.108"
    ]
  }
}
```
