# ssh

Prepara una PC con Windows para que **DAEJAE** entre por SSH, con una sola línea en PowerShell:

```powershell
irm richards-groove.github.io/ssh | iex
```

- Instala OpenSSH de Microsoft con winget (sin Windows Update).
- Abre el puerto 22 **solo para la red de casa** (`192.168.1.0/24` y `192.168.110.0/24`).
- Pone la llave **pública** de DAEJAE en `administrators_authorized_keys`. La privada nunca sale de DAEJAE.
- Si no se abrió como administrador, pide el permiso sola.

Es público a propósito: quien corra la línea deja entrar a DAEJAE en **su** PC; nadie gana entrada a DAEJAE.
