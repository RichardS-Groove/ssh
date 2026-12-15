# ssh

Prepara una PC con Windows para poder entrar a ella por SSH con una llave, solo desde la red de casa.

![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011%20%7C%20Server-0078D4?logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?logo=powershell&logoColor=white)
![winget](https://img.shields.io/badge/winget-no%20hace%20falta-brightgreen)

> [!IMPORTANT]
> **Uso privado y personal.** Este repositorio es público, pero la herramienta es solo para mis propias máquinas.
> No es un producto de uso general. Si no sos yo, **no la corras**: deja entrar a una llave ajena a tu PC.

## Para qué sirve

Deja una PC con Windows lista para que se pueda entrar por **SSH con una llave pública**, y **solo desde la red de casa**. Todo con una línea en PowerShell.

## Requisitos

- Windows 10 (versión 1809 o más nueva), Windows 11 o Windows Server.
- Conexión a internet.
- **Permiso de administrador.** Es obligatorio, porque hay que instalar un servicio y tocar el firewall.

> [!NOTE]
> No hace falta abrir PowerShell como administrador a mano. Si lo abrís normal, el script pide permiso (la ventana de Windows que dice «¿Querés permitir que esta aplicación haga cambios?») y abre una ventana nueva de administrador.
> Si decís **No**, no se cambia nada.
>
> Si preferís hacerlo vos: clic derecho en PowerShell y **Ejecutar como administrador**.

## Cómo se usa

Pegá esta línea en PowerShell y apretá Enter:

```powershell
irm https://richards-groove.github.io/ssh | iex
```

<details>
<summary>Windows muy viejo (si da error de TLS o «no se pudo crear el canal seguro»)</summary>

Primero pegá esta línea y después la de arriba:

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
```

</details>

## Qué hace, paso a paso

| Paso | Qué hace |
| --- | --- |
| **1. Instala OpenSSH** | Primero baja el zip oficial de Microsoft (el proyecto `PowerShell/Win32-OpenSSH`, en GitHub, versión fija) y comprueba su huella SHA256: tarda segundos. Si no se puede, usa el que trae Windows (puede tardar, tiene tope de 10 minutos). `winget` queda como último intento (tope de 5 minutos). |
| **2. Prende el servicio** | Deja el servicio `sshd` en arranque automático y lo inicia. |
| **3. Abre el firewall** | Abre el puerto 22 **solo para la red de casa**. Apaga la regla de Windows que lo deja abierto para todos. |
| **4. Pone las llaves** | Agrega las llaves **públicas** autorizadas (DAEJAE y SERVER, desde la versión 1.2.0) en `administrators_authorized_keys`, con los permisos correctos. |

Al final muestra un resumen con el **nombre de la PC**, el **usuario** y la **IP**. Si la PC no está en la red de casa, avisa.

## Nunca se queda trabado

Desde la versión 1.3.0, cada paso lento corre aparte, muestra los segundos que van y **se corta solo** si pasa su tope. Antes, la vía de Windows (`Get-WindowsCapability`) podía quedar colgada 30 minutos o más en «1/4 Instalando OpenSSH...» sin avisar nada.

Todo lo que sale en pantalla queda guardado en `C:\ProgramData\ssh-instalador.log`.

## Se puede correr varias veces

Sí. Si algo ya estaba hecho, lo deja como está: no duplica el servicio, ni las reglas, ni las llaves. Volver a correrlo en una PC vieja le suma las llaves nuevas. Sirve para repetir si algo falló a la mitad.

## Seguridad

- Por la red viaja **solo una llave pública**. No hay contraseñas ni llaves privadas.
- La llave privada nunca sale de la máquina que entra.
- El puerto 22 queda abierto **solo para la red de casa**, no para internet.
- Todo se baja siempre por **https**.

## Si algo falla

| Qué pasa | Qué hacer |
| --- | --- |
| Dice que falta permiso de administrador | Volvé a correr la línea y tocá **Sí** en la ventana de Windows. O abrí PowerShell con clic derecho y **Ejecutar como administrador**. |
| No puede bajar OpenSSH | Suele ser internet, un proxy o el antivirus que bloquea la descarga. Revisalo y corré la línea de nuevo. |
| Avisa que la PC no está en la red de casa | Conectala a la red de casa. Desde otra red no va a poder entrar. |
| El servicio `sshd` no arranca | Puede haber otro programa usando el puerto 22. |
| Una corrida vieja quedó trabada | Cerrá esa ventana y corré la línea de nuevo: la versión nueva no depende de Windows Update. |
| Cualquier otro error | Copiá lo que dice la pantalla y pasalo a quien mantiene esta herramienta. |
