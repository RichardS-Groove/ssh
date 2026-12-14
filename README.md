# ssh

Prepara una PC con Windows (10, 11 o Server) para que **DAEJAE** entre por SSH, con una sola linea en PowerShell:

```powershell
irm https://richards-groove.github.io/ssh | iex
```

Si dice algo de TLS o "no se pudo crear el canal seguro" (Windows viejo), primero pegar esto y despues la linea de arriba:

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
```

- Instala OpenSSH Server **sin winget**: primero el que trae Windows; si no se puede, baja el zip oficial de Microsoft (`PowerShell/Win32-OpenSSH` en GitHub, x64, x86 o ARM64); winget queda solo como ultimo intento.
- Abre el puerto 22 **solo para la red de casa** (`192.168.1.0/24` y `192.168.110.0/24`) y apaga la regla de Windows que lo abre a todos.
- Pone la llave **publica** de DAEJAE en `administrators_authorized_keys`. La privada nunca sale de DAEJAE.
- Si no se abrio como administrador (o en PowerShell de 32 bits), se relanza sola con el permiso.
- Se puede correr varias veces: no duplica nada.

Es publico a proposito: quien corra la linea deja entrar a DAEJAE en **su** PC; nadie gana entrada a DAEJAE.