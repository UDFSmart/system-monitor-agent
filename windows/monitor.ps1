# ==========================================================
# Windows 7 System Monitor
# PowerShell + WMI + HTTP POST
# ==========================================================

# ---------------- CONFIG ----------------

$ServerUrl = "https://smart.udfsoft.com/api/v1/devices/commands/INFO"
$ApiKey = "xxxxxxxxxx"

$DeviceID = "xxxx-xxxx-xxxx-xxxx-xxxx"
$Platform = "windows"

$IntervalSeconds = 60
$RequestTimeoutSeconds = 10

$LogFile = "C:\SystemMonitor\monitor.log"
$LogPayloadJson = $true

# ----------------------------------------

function Escape-JsonString {
    param([string]$Text)

    if ($null -eq $Text) {
        return ""
    }

    $Sb = New-Object System.Text.StringBuilder
    foreach ($Ch in $Text.ToCharArray()) {
        $Code = [int]$Ch
        switch ($Code) {
            8  { [void]$Sb.Append("\b") }
            9  { [void]$Sb.Append("\t") }
            10 { [void]$Sb.Append("\n") }
            12 { [void]$Sb.Append("\f") }
            13 { [void]$Sb.Append("\r") }
            34 { [void]$Sb.Append('\"') }
            92 { [void]$Sb.Append("\\") }
            default {
                if ($Code -lt 32) {
                    [void]$Sb.Append(("\u{0:x4}" -f $Code))
                }
                else {
                    [void]$Sb.Append($Ch)
                }
            }
        }
    }

    return $Sb.ToString()
}

function ConvertTo-JsonString {
    param(
        $Value,
        [hashtable]$Visited = @{}
    )

    if ($null -eq $Value) {
        return "null"
    }

    if ($Value -is [bool]) {
        if ($Value) { return "true" } else { return "false" }
    }

    if ($Value -is [byte] -or
        $Value -is [sbyte] -or
        $Value -is [int16] -or
        $Value -is [uint16] -or
        $Value -is [int32] -or
        $Value -is [uint32] -or
        $Value -is [int64] -or
        $Value -is [uint64]) {
        return $Value.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    if ($Value -is [single] -or
        $Value -is [double] -or
        $Value -is [decimal]) {
        $Num = [double]$Value
        if ([double]::IsNaN($Num) -or [double]::IsInfinity($Num)) {
            return "null"
        }
        return $Num.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    if ($Value -is [string] -or $Value -is [char]) {
        return '"' + (Escape-JsonString -Text ([string]$Value)) + '"'
    }

    if ($Value -is [datetime]) {
        return '"' + (Escape-JsonString -Text ($Value.ToString("o"))) + '"'
    }

    if ($Value -is [System.Enum]) {
        return '"' + (Escape-JsonString -Text ($Value.ToString())) + '"'
    }

    $RefId = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($Value)
    if ($Visited.ContainsKey($RefId)) {
        return "null"
    }

    if ($Value -is [System.Collections.IDictionary]) {
        $Visited[$RefId] = $true
        $Pairs = New-Object System.Collections.Generic.List[string]

        foreach ($Key in $Value.Keys) {
            $KeyJson = '"' + (Escape-JsonString -Text ([string]$Key)) + '"'
            $ValJson = ConvertTo-JsonString -Value $Value[$Key] -Visited $Visited
            $Pairs.Add("${KeyJson}:${ValJson}")
        }

        $Visited.Remove($RefId)
        return "{" + ($Pairs -join ",") + "}"
    }

    if ($Value -is [System.Collections.IEnumerable]) {
        $Visited[$RefId] = $true
        $Items = New-Object System.Collections.Generic.List[string]

        foreach ($Item in $Value) {
            $Items.Add((ConvertTo-JsonString -Value $Item -Visited $Visited))
        }

        $Visited.Remove($RefId)
        return "[" + ($Items -join ",") + "]"
    }

    # Only NoteProperty members (avoids PSParameterizedProperty and internal PSObject wrappers)
    $NoteProps = @()
    if ($Value.PSObject -and $Value.PSObject.Properties) {
        $NoteProps = @($Value.PSObject.Properties | Where-Object { $_.MemberType -eq "NoteProperty" })
    }

    if ($NoteProps.Count -gt 0) {
        $Visited[$RefId] = $true
        $Pairs = New-Object System.Collections.Generic.List[string]

        foreach ($Prop in $NoteProps) {
            $KeyJson = '"' + (Escape-JsonString -Text ([string]$Prop.Name)) + '"'
            $PropVal = $null
            try {
                $PropVal = $Prop.Value
            }
            catch {
                $PropVal = $null
            }
            $ValJson = ConvertTo-JsonString -Value $PropVal -Visited $Visited
            $Pairs.Add("${KeyJson}:${ValJson}")
        }

        $Visited.Remove($RefId)
        return "{" + ($Pairs -join ",") + "}"
    }

    return '"' + (Escape-JsonString -Text ($Value.ToString())) + '"'
}

function Write-Log {
    param([string]$Message)

    $Time = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    try {
        $LogDir = Split-Path -Path $LogFile -Parent
        if ($LogDir -and -not (Test-Path -Path $LogDir)) {
            New-Item -Path $LogDir -ItemType Directory -Force | Out-Null
        }

        Add-Content -Path $LogFile `
            -Value "[$Time] $Message" `
            -Encoding UTF8
    }
    catch {
    }
}

function Get-SystemData {

    # CPU
    $Cpu = Get-WmiObject Win32_Processor |
        Select-Object -First 1

    $CpuUsage = if ($Cpu) { $Cpu.LoadPercentage } else { $null }

    # RAM
    $OS = Get-WmiObject Win32_OperatingSystem |
        Select-Object -First 1

    $TotalRAM = [math]::Round(
        [double]$OS.TotalVisibleMemorySize / 1024,
        2
    )

    $FreeRAM = [math]::Round(
        [double]$OS.FreePhysicalMemory / 1024,
        2
    )

    $UsedRAM = [math]::Round(
        $TotalRAM - $FreeRAM,
        2
    )

    $RAMPercent = 0

    if ($TotalRAM -gt 0) {
        $RAMPercent = [math]::Round(
            ($UsedRAM / $TotalRAM) * 100,
            2
        )
    }

    # Uptime
    $BootTime = [System.Management.ManagementDateTimeConverter]::ToDateTime(
        $OS.LastBootUpTime
    )

    $UptimeSeconds = [math]::Round(
        ((Get-Date) - $BootTime).TotalSeconds
    )

    # Battery
    $BatteryPercent = $null
    $BatteryStatus = "unknown"
    $BatteryCharging = $null
    $BatteryPresent = $false

    $Battery = Get-WmiObject Win32_Battery `
        -ErrorAction SilentlyContinue |
        Select-Object -First 1

    if ($Battery) {

        $BatteryPresent = $true

        $BatteryPercent = [int]$Battery.EstimatedChargeRemaining

        switch ([int]$Battery.BatteryStatus) {

            1 {
                $BatteryStatus = "discharging"
                $BatteryCharging = $false
            }

            2 {
                $BatteryStatus = "ac"
                $BatteryCharging = $false
            }

            3 {
                $BatteryStatus = "fully_charged"
                $BatteryCharging = $false
            }

            4 {
                $BatteryStatus = "low"
                $BatteryCharging = $false
            }

            5 {
                $BatteryStatus = "critical"
                $BatteryCharging = $false
            }

            6 {
                $BatteryStatus = "charging"
                $BatteryCharging = $true
            }

            7 {
                $BatteryStatus = "charging"
                $BatteryCharging = $true
            }

            8 {
                $BatteryStatus = "charging"
                $BatteryCharging = $true
            }

            9 {
                $BatteryStatus = "charging"
                $BatteryCharging = $true
            }

            10 {
                $BatteryStatus = "unknown"
            }

            11 {
                $BatteryStatus = "partially_charged"
                $BatteryCharging = $false
            }

            default {
                $BatteryStatus = "unknown"
            }
        }
    }

    # Disks
    $Disks = @()

    $LogicalDisks = Get-WmiObject Win32_LogicalDisk `
        -Filter "DriveType=3"

    foreach ($Disk in $LogicalDisks) {

        $TotalGb = [math]::Round([double]$Disk.Size / 1GB, 2)
        $FreeGb = [math]::Round([double]$Disk.FreeSpace / 1GB, 2)
        $UsedPercent = 0

        if ([double]$Disk.Size -gt 0) {
            $UsedPercent = [math]::Round(
                (([double]$Disk.Size - [double]$Disk.FreeSpace) / [double]$Disk.Size) * 100,
                2
            )
        }

        $Disks += @{
            drive        = $Disk.DeviceID
            total_gb     = $TotalGb
            free_gb      = $FreeGb
            used_percent = $UsedPercent
        }
    }

    # Network IP addresses
    $IPAddresses = @()

    $Adapters = Get-WmiObject Win32_NetworkAdapterConfiguration `
        -Filter "IPEnabled=True"

    foreach ($Adapter in $Adapters) {

        if ($Adapter.IPAddress) {

            foreach ($IP in $Adapter.IPAddress) {

                if ($IP -match "^\d{1,3}(\.\d{1,3}){3}$") {

                    if ($IP -ne "127.0.0.1") {

                        $IPAddresses += $IP
                    }
                }
            }
        }
    }

    # Windows information
    $WindowsVersion = $OS.Caption
    $WindowsBuild = $OS.BuildNumber

    # Create data object (pure hashtables for PS 2.0+ compatibility)
    $Data = @{

        device = $env:COMPUTERNAME

        timestamp = (Get-Date).ToString(
            "yyyy-MM-ddTHH:mm:sszzz"
        )

        os = @{

            name  = $WindowsVersion
            build = $WindowsBuild
        }

        uptime_seconds = $UptimeSeconds

        cpu = @{

            usage_percent = $CpuUsage
        }

        ram = @{

            total_mb      = $TotalRAM
            used_mb       = $UsedRAM
            free_mb       = $FreeRAM
            usage_percent = $RAMPercent
        }

        battery = @{

            present  = $BatteryPresent
            percent  = $BatteryPercent
            status   = $BatteryStatus
            charging = $BatteryCharging
        }

        disks = @($Disks)

        network = @{

            ip = @($IPAddresses)
        }
    }

    return $Data
}

function Send-SystemData {

    param($Data)

    $Json = ConvertTo-JsonString -Value $Data

    $Bytes = [System.Text.Encoding]::UTF8.GetBytes($Json)

#    Write-Log "Sending POST to $ServerUrl (bytes: $($Bytes.Length)): $Json"

    $Request = [System.Net.HttpWebRequest]::Create($ServerUrl)

    $Request.Method = "POST"
    $Request.ContentType = "application/json; charset=utf-8"
    $Request.Timeout = $RequestTimeoutSeconds * 1000
    $Request.ReadWriteTimeout = $RequestTimeoutSeconds * 1000

    $Request.Headers.Add("X-API-Key", $ApiKey)
	
	$Request.Headers.Add("X-DEVICE-ID", $DeviceID)
	$Request.Headers.Add("X-Platform", $Platform)

    $Request.ContentLength = $Bytes.Length

    $Stream = $Request.GetRequestStream()

    try {
        $Stream.Write($Bytes, 0, $Bytes.Length)
    }
    finally {
        $Stream.Close()
    }

    $Response = $Request.GetResponse()

    try {
        $StatusCode = [int]$Response.StatusCode
        return $StatusCode
    }
    finally {
        $Response.Close()
    }
}

# ---------------- MAIN LOOP ----------------

Write-Log "Monitor started"

while ($true) {

    try {

        $Data = Get-SystemData

        $StatusCode = Send-SystemData -Data $Data

        Write-Log "Data sent successfully. HTTP $StatusCode"

    }
    catch {

        Write-Log "ERROR: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds $IntervalSeconds
}
