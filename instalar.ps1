# Prepara esta PC para que DAEJAE y SERVER entren por SSH (solo dentro de la red de casa).
# Uso, en PowerShell:   irm https://richards-groove.github.io/ssh | iex   (index.html baja este archivo, siempre la ultima version)
# Que hace: instala OpenSSH Server (primero el zip oficial de Microsoft, rapido y comprobado con su huella SHA256;
# si no se puede, el de Windows; ultimo intento winget), abre el puerto 22 SOLO para la red de casa
# y pone las llaves PUBLICAS de DAEJAE y SERVER. Ninguna clave privada pasa por aca.
# Ningun paso puede quedar trabado: cada paso lento corre aparte, muestra los segundos y se corta solo.
# Deja un registro en C:\ProgramData\ssh-instalador.log
# Todo el texto es ASCII a proposito (con irm|iex los acentos se rompen en PowerShell 5.1).
# Repo: https://github.com/RichardS-Groove/ssh   Version 1.4.0

& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  $llaves = @(
    'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICwkCw/K5vmpv4XYr3ze+/DWeGHZizNA2BtnKxkO9GeK DAEJAE',
    'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGnygpRkLulqBr87RkLvmt7fJUZ+BqYGOIMx3Ip+VSI2 SERVER'
  )
  $redes  = @('192.168.1.0/24', '192.168.110.0/24')
  $enlace = 'https://richards-groove.github.io/ssh/'

  # OpenSSH oficial de Microsoft, version fija y su huella (sale de la pagina de la version en GitHub).
  $sshVersion = '10.4.0.0p1-Preview'
  $sshZips = @{
    'AMD64' = @('OpenSSH-Win64.zip', 'b67ff8becd203502190ec42ac7787c24c2cd3325ed7700485fe7a1c83d2a7957')
    'x86'   = @('OpenSSH-Win32.zip', '4f7218ec8f1df9217ed17fbfaf16057d7d40559a04eeae710ce234feabbd618b')
    'ARM64' = @('OpenSSH-ARM64.zip', 'd2b1928225479fec9e0c938f527fdb5ed676446cca1bbcc5af84aca1f272842e')
  }

  # Topes de tiempo (segundos) de cada paso lento.
  $topeBajar   = 180
  $topeWindows = 600
  $topeWinget  = 300
  $topeCorto   = 120

  # Windows PowerShell 5.1 viejo usa TLS 1.0/1.1 y GitHub lo rechaza.
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
  # Solo para esta ventana. Si una politica lo bloquea, se sigue igual.
  try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force } catch {}

  $ps64 = Join-Path $env:windir 'System32\WindowsPowerShell\v1.0\powershell.exe'

  # --- Permiso de administrador (y PowerShell de 64 bits) ---
  $esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  $en32 = ([Environment]::Is64BitOperatingSystem) -and (-not [Environment]::Is64BitProcess)
  if ((-not $esAdmin) -or $en32) {
    if (-not $esAdmin) { Write-Host 'Hace falta permiso de administrador: acepta la ventana que aparece.' -ForegroundColor Yellow }
    $ps = $ps64
    if ($en32) { $ps = Join-Path $env:windir 'Sysnative\WindowsPowerShell\v1.0\powershell.exe' }
    $orden = '[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; irm ' + $enlace + ' | iex'
    try {
      Start-Process -FilePath $ps -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -NoExit -Command "' + $orden + '"')
      Write-Host 'Segui en la ventana nueva (azul, de administrador).' -ForegroundColor Yellow
    } catch {
      Write-Host 'No se dio el permiso de administrador. Volve a correr la linea y toca "Si" en la ventana.' -ForegroundColor Red
      Write-Host 'Si no te deja, abri PowerShell con clic derecho > "Ejecutar como administrador" y pega la linea de nuevo.' -ForegroundColor Red
    }
    return
  }

  # --- Ayudas ---
  function Fallar($mensaje) { throw $mensaje }

  function Primera-Linea($texto) { ([string]$texto -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1 | ForEach-Object { $_.Trim() }) }

  function Entre-Comillas($texto) { "'" + ([string]$texto).Replace("'", "''") + "'" }

  # Corre un pedazo de codigo en otro PowerShell, escondido, con tope de tiempo.
  # Muestra los segundos que van, y si pasa el tope lo corta (con todo lo que haya abierto).
  # Devuelve 'OK', 'TIEMPO' o 'ERROR <mensaje>'.
  function Correr-Aparte($titulo, [string]$codigo, [int]$tope) {
    $resultado = Join-Path $env:TEMP ('ssh-paso-' + [guid]::NewGuid().ToString('N') + '.txt')
    $r = Entre-Comillas $resultado
    $envoltura = "`$ErrorActionPreference = 'Stop'; `$ProgressPreference = 'SilentlyContinue'; " +
      "try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}; " +
      "try { " + $codigo + "`n Set-Content -LiteralPath " + $r + " -Value 'OK' } " +
      "catch { Set-Content -LiteralPath " + $r + " -Value ('ERROR ' + `$_.Exception.Message) }"
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = $ps64
    $info.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($envoltura))
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($info)
    $inicio = Get-Date
    $cortado = $false
    while (-not $p.WaitForExit(5000)) {
      $s = [int]((Get-Date) - $inicio).TotalSeconds
      if ($s -ge $tope) {
        try { & taskkill.exe /PID $p.Id /T /F | Out-Null } catch {}
        try { if (-not $p.HasExited) { $p.Kill() } } catch {}
        $cortado = $true
        break
      }
      Write-Host ("`r     " + $titulo + ': ' + $s + ' s (se corta solo a los ' + $tope + ' s)   ') -NoNewline
    }
    Write-Host ("`r" + (' ' * 78) + "`r") -NoNewline
    $salida = 'ERROR termino sin decir nada'
    if ($cortado) { $salida = 'TIEMPO' }
    elseif (Test-Path -LiteralPath $resultado) { $salida = Primera-Linea (Get-Content -LiteralPath $resultado -Raw) }
    Remove-Item -LiteralPath $resultado -Force -ErrorAction SilentlyContinue
    return $salida
  }

  function Actualizar-Path {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($m, $u) | Where-Object { $_ }) -join ';'
  }

  function Agregar-PathMaquina($carpeta) {
    $clave = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\Environment', $true)
    try {
      $viejo = [string]$clave.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
      $ya = @($viejo.Split(';') | Where-Object { $_.TrimEnd('\') -ieq $carpeta.TrimEnd('\') })
      if ($ya.Count -eq 0) {
        $clave.SetValue('Path', ($viejo.TrimEnd(';') + ';' + $carpeta), [Microsoft.Win32.RegistryValueKind]::ExpandString)
      }
    } finally { $clave.Close() }
    # Truco para que Windows avise del cambio a las ventanas nuevas.
    try { [Environment]::SetEnvironmentVariable('SSH_AVISO', '1', 'User'); [Environment]::SetEnvironmentVariable('SSH_AVISO', $null, 'User') } catch {}
    Actualizar-Path
  }

  function Hay-Sshd { return [bool](Get-Service -Name sshd -ErrorAction SilentlyContinue) }

  # Via 1: el zip oficial de Microsoft (PowerShell/Win32-OpenSSH en GitHub). Unos 6 MB: tarda segundos.
  # No usa winget ni Windows Update. Se comprueba la huella SHA256 antes de usarlo.
  function Instalar-ConZip {
    $arq = $env:PROCESSOR_ARCHITEW6432
    if (-not $arq) { $arq = $env:PROCESSOR_ARCHITECTURE }
    if (-not $sshZips.ContainsKey($arq)) { Fallar ('No conozco este tipo de procesador: ' + $arq) }
    $nombre = $sshZips[$arq][0]
    $huella = $sshZips[$arq][1]
    $destino = Join-Path $env:ProgramFiles 'OpenSSH'
    $temporal = Join-Path $env:TEMP ('openssh-' + [guid]::NewGuid().ToString('N'))
    try {
      if (-not (Test-Path (Join-Path $destino 'sshd.exe'))) {
        New-Item -ItemType Directory -Path $temporal -Force | Out-Null
        $zip = Join-Path $temporal $nombre
        $url = 'https://github.com/PowerShell/Win32-OpenSSH/releases/download/' + $sshVersion + '/' + $nombre
        $bajo = $false
        $ultimo = ''
        for ($i = 1; ($i -le 3) -and (-not $bajo); $i++) {
          Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
          $codigo = "try { [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials } catch {}; " +
            "Invoke-WebRequest -Uri " + (Entre-Comillas $url) + " -OutFile " + (Entre-Comillas $zip) + " -UseBasicParsing -TimeoutSec 60"
          $res = Correr-Aparte ('Bajando OpenSSH (intento ' + $i + ' de 3)') $codigo $topeBajar
          if ($res -eq 'OK') {
            $real = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
            if ($real -eq $huella) { $bajo = $true } else { $ultimo = 'el archivo bajado no coincide con la huella oficial' }
          } elseif ($res -eq 'TIEMPO') {
            $ultimo = 'tardo mas de ' + $topeBajar + ' s'
          } else {
            $ultimo = $res -replace '^ERROR\s*', ''
          }
          if ((-not $bajo) -and ($i -lt 3)) { Write-Host ('     No salio (' + $ultimo + '). Pruebo de nuevo...'); Start-Sleep -Seconds 3 }
        }
        if (-not $bajo) { Fallar ('No pude bajar OpenSSH de GitHub (' + $ultimo + ').') }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $descomprimido = Join-Path $temporal 'x'
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $descomprimido)
        $carpeta = Get-ChildItem $descomprimido -Directory | Select-Object -First 1
        if ((-not $carpeta) -or (-not (Test-Path (Join-Path $carpeta.FullName 'sshd.exe')))) {
          Fallar 'El zip quedo incompleto: puede que el antivirus (Defender) borro archivos.'
        }
        if (-not (Test-Path $destino)) { New-Item -ItemType Directory -Path $destino -Force | Out-Null }
        Copy-Item -Path (Join-Path $carpeta.FullName '*') -Destination $destino -Recurse -Force
        try { Get-ChildItem $destino -Recurse -File | Unblock-File } catch {}
      }
      Agregar-PathMaquina $destino
      if (-not (Hay-Sshd)) {
        $instalador = Join-Path $destino 'install-sshd.ps1'
        if (Test-Path $instalador) { $null = Correr-Aparte 'Registrando el servicio' ('& ' + (Entre-Comillas $instalador) + ' | Out-Null') $topeCorto }
        if (-not (Hay-Sshd)) {
          # Plan B: registrar el servicio a mano (lo mismo que hace install-sshd.ps1).
          New-Service -Name sshd -BinaryPathName ('"' + (Join-Path $destino 'sshd.exe') + '"') -DisplayName 'OpenSSH SSH Server' -StartupType Automatic | Out-Null
          & sc.exe privs sshd 'SeAssignPrimaryTokenPrivilege/SeTcbPrivilege/SeBackupPrivilege/SeRestorePrivilege/SeImpersonatePrivilege' | Out-Null
        }
      }
      # Llaves del servidor y permisos (la primera vez).
      $datos = Join-Path $env:ProgramData 'ssh'
      if (-not (Test-Path $datos)) { New-Item -ItemType Directory -Path $datos -Force | Out-Null }
      if (@(Get-ChildItem $datos -Filter 'ssh_host_*_key' -ErrorAction SilentlyContinue).Count -eq 0) {
        $null = Correr-Aparte 'Creando las llaves de esta PC' ('& ' + (Entre-Comillas (Join-Path $destino 'ssh-keygen.exe')) + ' -A | Out-Null') $topeCorto
        $arreglo = Join-Path $destino 'FixHostFilePermissions.ps1'
        if (Test-Path $arreglo) { $null = Correr-Aparte 'Ajustando permisos' ('& ' + (Entre-Comillas $arreglo) + ' -Confirm:$false | Out-Null') $topeCorto }
      }
      return (Hay-Sshd)
    } finally {
      if (Test-Path $temporal) { Remove-Item $temporal -Recurse -Force -ErrorAction SilentlyContinue }
    }
  }

  # Via 2: el OpenSSH que trae Windows. Puede tardar mucho (lo baja de Windows Update) o quedar
  # colgado (Windows Update ocupado, WSUS de empresa, reinicio pendiente): por eso corre aparte y con tope.
  function Instalar-ConWindows {
    $codigo = "`$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1; " +
      "if (-not `$cap) { throw 'este Windows no trae OpenSSH propio' }; " +
      "if (`$cap.State -ne 'Installed') { Add-WindowsCapability -Online -Name `$cap.Name | Out-Null }"
    $res = Correr-Aparte 'Instalando con Windows (puede tardar)' $codigo $topeWindows
    if ($res -eq 'TIEMPO') { Write-Host ('     Windows tardo mas de ' + [int]($topeWindows / 60) + ' minutos. Lo corto y pruebo otra via.') -ForegroundColor Yellow; return $false }
    if ($res -ne 'OK') { Write-Host ('     Windows no pudo (' + ($res -replace '^ERROR\s*', '') + '). Pruebo otra via.') -ForegroundColor Yellow; return $false }
    return (Hay-Sshd)
  }

  # Via 3 (ultimo intento): winget, si existe.
  function Instalar-ConWinget {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { return $false }
    $codigo = "winget install --id Microsoft.OpenSSH.Preview -e --source winget --silent --disable-interactivity --accept-source-agreements --accept-package-agreements | Out-Null"
    $res = Correr-Aparte 'Instalando con winget' $codigo $topeWinget
    if ($res -eq 'TIEMPO') { Write-Host '     winget tardo demasiado. Lo corto.' -ForegroundColor Yellow }
    return (Hay-Sshd)
  }

  # sc.exe no se queda esperando (Start-Service si, para siempre, si el servicio se cuelga al arrancar).
  function Arrancar-Sshd([int]$segundos) {
    if ([string](Get-Service sshd).Status -eq 'Running') { return $true }
    & sc.exe start sshd | Out-Null
    for ($i = 0; $i -lt $segundos; $i++) {
      if ([string](Get-Service sshd).Status -eq 'Running') { return $true }
      Start-Sleep -Seconds 1
    }
    return $false
  }

  # Corre un programa y devuelve lo que dijo (salida y errores), sin que un error corte el script.
  function Salida-De($exe, $argumentos) {
    $o = Join-Path $env:TEMP ('ssh-salida-' + [guid]::NewGuid().ToString('N'))
    try {
      Start-Process -FilePath $exe -ArgumentList $argumentos -NoNewWindow -Wait -RedirectStandardOutput ($o + '.out') -RedirectStandardError ($o + '.err')
      return ((@(Get-Content -LiteralPath ($o + '.out'), ($o + '.err') -ErrorAction SilentlyContinue) | Where-Object { $_.Trim() }) -join ' | ')
    } catch { return ('no pude correrlo: ' + (Primera-Linea $_.Exception.Message)) }
    finally { Remove-Item -Path ($o + '.*') -Force -ErrorAction SilentlyContinue }
  }

  # Arregla lo que suele dejar el servicio sin arrancar: el servicio apunta a un sshd.exe roto o que no existe
  # (instalacion de Windows cortada a la mitad), falta sshd_config, faltan las llaves de la PC o tienen permisos abiertos.
  function Reparar-Sshd {
    $clave = 'HKLM:\SYSTEM\CurrentControlSet\Services\sshd'
    $actual = [string](Get-ItemProperty -Path $clave).ImagePath
    $exeActual = $actual.Trim().Trim('"')
    if ($actual -match '^\s*"?([^"]+?\.exe)') { $exeActual = $matches[1] }
    Write-Host ('     El servicio apunta a: ' + $exeActual)
    # El de Program Files es el zip comprobado con su huella: si esta, se usa ese.
    $exe = ''
    foreach ($c in @((Join-Path $env:ProgramFiles 'OpenSSH\sshd.exe'), $exeActual, (Join-Path $env:windir 'System32\OpenSSH\sshd.exe'))) {
      if ($c -and (Test-Path -LiteralPath $c)) { $exe = $c; break }
    }
    if (-not $exe) { Fallar 'No hay ningun sshd.exe en esta PC.' }
    $dir = Split-Path -Parent $exe
    $datos = Join-Path $env:ProgramData 'ssh'
    if (-not (Test-Path $datos)) { New-Item -ItemType Directory -Path $datos -Force | Out-Null }
    $cfg = Join-Path $datos 'sshd_config'
    $def = Join-Path $dir 'sshd_config_default'
    if ((-not (Test-Path $cfg)) -and (Test-Path $def)) { Copy-Item -LiteralPath $def -Destination $cfg; Write-Host '     Puse el sshd_config de fabrica.' }
    if (@(Get-ChildItem $datos -Filter 'ssh_host_*_key' -ErrorAction SilentlyContinue).Count -eq 0) {
      $null = Salida-De (Join-Path $dir 'ssh-keygen.exe') '-A'
      Write-Host '     Cree las llaves de esta PC.'
    }
    # sshd no arranca si las llaves de la PC las puede leer cualquiera: solo SYSTEM y administradores.
    foreach ($k in @(Get-ChildItem $datos -Filter 'ssh_host_*' -ErrorAction SilentlyContinue)) {
      & icacls.exe $k.FullName /setowner '*S-1-5-32-544' | Out-Null
      & icacls.exe $k.FullName /inheritance:r /grant '*S-1-5-18:F' /grant '*S-1-5-32-544:F' | Out-Null
    }
    $logs = Join-Path $datos 'logs'
    if (-not (Test-Path $logs)) { New-Item -ItemType Directory -Path $logs -Force | Out-Null }
    # El instalador oficial de Microsoft borra el servicio y lo crea de nuevo, y deja los permisos de los programas
    # y de C:\ProgramData\ssh como los exige sshd 10 (si no, el servicio se cae apenas arranca).
    $oficial = Join-Path $dir 'install-sshd.ps1'
    if (Test-Path -LiteralPath $oficial) {
      Write-Host ('     Vuelvo a crear el servicio con el instalador oficial (' + $dir + ').') -ForegroundColor Yellow
      $res = Correr-Aparte 'Instalador oficial' ('& ' + (Entre-Comillas $oficial) + ' -Confirm:$false *>&1 | Out-Null') $topeCorto
      if ($res -ne 'OK') { Write-Host ('     El instalador oficial dijo: ' + ($res -replace '^ERROR\s*', '')) -ForegroundColor Yellow }
    }
    if ((-not (Hay-Sshd)) -or ($exe -ne $exeActual)) {
      if (-not (Hay-Sshd)) {
        New-Service -Name sshd -BinaryPathName ('"' + $exe + '"') -DisplayName 'OpenSSH SSH Server' -StartupType Automatic | Out-Null
      } elseif (-not (Test-Path -LiteralPath $oficial)) {
        Write-Host ('     Lo cambio a: ' + $exe) -ForegroundColor Yellow
        Set-ItemProperty -Path $clave -Name ImagePath -Value ('"' + $exe + '"')
      }
      & sc.exe privs sshd 'SeAssignPrimaryTokenPrivilege/SeTcbPrivilege/SeBackupPrivilege/SeRestorePrivilege/SeImpersonatePrivilege' | Out-Null
    }
    Set-Service -Name sshd -StartupType Automatic
    $script:exeSshd = $exe
    $prueba = Salida-De $exe '-t'
    if ($prueba) { Write-Host ('     Prueba de sshd: ' + $prueba) -ForegroundColor Yellow } else { Write-Host '     Prueba de sshd: configuracion OK.' }
    $otro = Get-NetTCPConnection -LocalPort 22 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($otro) {
      $proc = Get-Process -Id $otro.OwningProcess -ErrorAction SilentlyContinue
      Write-Host ('     OJO: el puerto 22 ya lo usa ' + $proc.ProcessName + ' (' + $otro.OwningProcess + ').') -ForegroundColor Yellow
    }
  }

  function Mostrar-Errores-Sshd {
    $desde = (Get-Date).AddMinutes(-10)
    $ev = @()
    try { $ev += @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Service Control Manager'; StartTime = $desde } -ErrorAction Stop | Where-Object { $_.Message -match 'sshd|OpenSSH' } | Select-Object -First 3) } catch {}
    try { $ev += @(Get-WinEvent -LogName 'OpenSSH/Operational' -MaxEvents 3 -ErrorAction Stop | Where-Object { $_.TimeCreated -ge $desde }) } catch {}
    foreach ($e in $ev) { Write-Host ('     Windows dice: ' + (Primera-Linea $e.Message)) -ForegroundColor Yellow }
    # sshd en modo prueba (-d), unos segundos: dice por que se cae.
    if ($script:exeSshd -and (Test-Path -LiteralPath $script:exeSshd)) {
      $o = Join-Path $env:TEMP ('sshd-d-' + [guid]::NewGuid().ToString('N'))
      try {
        $p = Start-Process -FilePath $script:exeSshd -ArgumentList '-d' -NoNewWindow -PassThru -RedirectStandardOutput ($o + '.out') -RedirectStandardError ($o + '.err')
        if (-not $p.WaitForExit(6000)) { try { $p.Kill() } catch {} }
        $lineas = @(Get-Content -LiteralPath ($o + '.err'), ($o + '.out') -ErrorAction SilentlyContinue | Where-Object { $_.Trim() })
        $malas = @($lineas | Where-Object { $_ -match 'error|fatal|denied|bad|permission|cannot|failed|unable|not' })
        if ($malas.Count -eq 0) { $malas = @($lineas | Select-Object -Last 3) }
        foreach ($l in ($malas | Select-Object -First 5)) { Write-Host ('     sshd -d: ' + $l.Trim()) -ForegroundColor Yellow }
      } catch {}
      finally { Remove-Item -Path ($o + '.*') -Force -ErrorAction SilentlyContinue }
    }
    try {
      $cap = Get-WindowsPackage -Online -ErrorAction Stop | Where-Object { $_.PackageName -match 'OpenSSH-Server' -and $_.PackageState -match 'Pending' } | Select-Object -First 1
      if ($cap) { Write-Host '     Windows tiene la instalacion de OpenSSH a medias: reinicio pendiente.' -ForegroundColor Yellow }
    } catch {}
  }

  $registro = Join-Path $env:ProgramData 'ssh-instalador.log'
  $grabando = $false
  try { Start-Transcript -Path $registro -Append | Out-Null; $grabando = $true } catch {}

  try {
    Write-Host ('Instalador SSH 1.4.0 - ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')) -ForegroundColor DarkGray

    # --- 1/4 ---
    Write-Host '1/4  Instalando OpenSSH...' -ForegroundColor Cyan
    if (Hay-Sshd) {
      Write-Host '     Ya estaba instalado.'
    } else {
      $listo = $false
      Write-Host '     Via 1: zip oficial de Microsoft (unos segundos).'
      try { $listo = Instalar-ConZip } catch {
        Write-Host ('     ' + (Primera-Linea $_.Exception.Message) + ' Pruebo otra via.') -ForegroundColor Yellow
        $listo = $false
      }
      if (-not $listo) { Write-Host '     Via 2: el OpenSSH de Windows.'; $listo = Instalar-ConWindows }
      if (-not $listo) { Write-Host '     Via 3: winget.'; $listo = Instalar-ConWinget }
      if (-not $listo) { Fallar 'No se pudo instalar OpenSSH por ninguna via. Revisa internet, el proxy o el antivirus, y volve a correr la linea.' }
      Actualizar-Path
      Write-Host '     Instalado.'
    }

    # --- 2/4 ---
    Write-Host '2/4  Prendiendo el servicio...' -ForegroundColor Cyan
    Set-Service -Name sshd -StartupType Automatic
    if (-not (Arrancar-Sshd 20)) {
      Write-Host '     No arranco. Busco la causa y la arreglo...' -ForegroundColor Yellow
      Reparar-Sshd
      if (-not (Arrancar-Sshd 20)) {
        Mostrar-Errores-Sshd
        Fallar 'El servicio sshd sigue sin arrancar. Si dice "reinicio pendiente", reinicia la PC y volve a correr la linea.'
      }
      Write-Host '     Arreglado: ya arranco.' -ForegroundColor Green
    }
    $escucha = $false
    for ($i = 0; ($i -lt 10) -and (-not $escucha); $i++) {
      $escucha = @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 22 }).Count -gt 0
      if (-not $escucha) { Start-Sleep -Seconds 1 }
    }
    if (-not $escucha) { Write-Host '     Aviso: no veo nada escuchando en el puerto 22 (puede haber otro programa usandolo).' -ForegroundColor Yellow }

    # --- 3/4 ---
    Write-Host '3/4  Abriendo el puerto 22 solo para la red de casa...' -ForegroundColor Cyan
    # La regla que crea Windows deja entrar a cualquiera: se apaga para que quede solo la de la red de casa.
    try {
      Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP', 'OpenSSH-SSHD' -ErrorAction SilentlyContinue | Where-Object { $_.Enabled -eq 'True' } | Disable-NetFirewallRule
    } catch {}
    try {
      Remove-NetFirewallRule -Name Casa-SSH-22 -ErrorAction SilentlyContinue
      New-NetFirewallRule -Name Casa-SSH-22 -DisplayName 'SSH casa' -Direction Inbound -Protocol TCP -LocalPort 22 -RemoteAddress $redes -Action Allow | Out-Null
    } catch {
      & netsh.exe advfirewall firewall delete rule 'name=SSH casa' | Out-Null
      & netsh.exe advfirewall firewall add rule 'name=SSH casa' dir=in action=allow protocol=TCP localport=22 ('remoteip=' + ($redes -join ',')) | Out-Null
      if ($LASTEXITCODE -ne 0) { Fallar 'No pude abrir el puerto 22 en el firewall de Windows.' }
    }

    # --- 4/4 ---
    Write-Host '4/4  Poniendo las llaves de DAEJAE y SERVER...' -ForegroundColor Cyan
    $carpetaSsh = Join-Path $env:ProgramData 'ssh'
    if (-not (Test-Path $carpetaSsh)) { New-Item -ItemType Directory -Path $carpetaSsh -Force | Out-Null }
    $archivo = Join-Path $carpetaSsh 'administrators_authorized_keys'
    $texto = ''
    if (Test-Path $archivo) { $texto = [IO.File]::ReadAllText($archivo) }
    $lineas = @($texto -split "`r?`n" | ForEach-Object { $_.Trim() })
    foreach ($llave in $llaves) {
      if ($lineas -notcontains $llave) {
        $salto = ''
        if (($texto.Length -gt 0) -and (-not $texto.EndsWith("`n"))) { $salto = "`r`n" }
        [IO.File]::AppendAllText($archivo, ($salto + $llave + "`r`n"), [Text.Encoding]::ASCII)
        $texto = [IO.File]::ReadAllText($archivo)
      }
    }
    & icacls.exe $archivo /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
    if ($LASTEXITCODE -ne 0) { Fallar 'No pude dejar los permisos del archivo de la llave.' }

    # Revisa que sshd_config use ese archivo para los administradores y no tenga la llave desactivada.
    $config = Join-Path $carpetaSsh 'sshd_config'
    if (Test-Path $config) {
      $cfg = @(Get-Content $config)
      if (@($cfg -match 'administrators_authorized_keys').Count -eq 0) {
        Write-Host '     Aviso: sshd_config no usa administrators_authorized_keys; si DAEJAE o SERVER no entran, avisale a Claude.' -ForegroundColor Yellow
      }
      if (@($cfg -match '^\s*PubkeyAuthentication\s+no').Count -gt 0) {
        Write-Host '     Aviso: sshd_config tiene PubkeyAuthentication en "no"; si DAEJAE o SERVER no entran, avisale a Claude.' -ForegroundColor Yellow
      }
    }

    # --- Final ---
    $ips = @()
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ($n.OperationalStatus -ne 'Up') { continue }
      foreach ($a in $n.GetIPProperties().UnicastAddresses) {
        if (($a.Address.AddressFamily -eq 'InterNetwork') -and $a.Address.ToString().StartsWith('192.168.')) { $ips += $a.Address.ToString() }
      }
    }
    Write-Host ''
    Write-Host 'Listo. Pasale esto a Claude:' -ForegroundColor Green
    Write-Host ('  NOMBRE: ' + $env:COMPUTERNAME + '   USUARIO: ' + $env:USERNAME + '   IP: ' + ($ips -join ', '))
    if (@($ips | Where-Object { $_ -match '^192\.168\.(1|110)\.' }).Count -eq 0) {
      Write-Host 'OJO: esta PC no esta en la red de casa (192.168.1.x o 192.168.110.x): desde afuera DAEJAE y SERVER no van a poder entrar.' -ForegroundColor Yellow
    }
  } catch {
    Write-Host ''
    Write-Host ('Algo fallo: ' + (Primera-Linea $_.Exception.Message)) -ForegroundColor Red
    Write-Host ('Mandale a Claude lo que salio arriba (queda guardado en ' + $registro + ').') -ForegroundColor Red
  } finally {
    if ($grabando) { try { Stop-Transcript | Out-Null } catch {} }
  }
}
