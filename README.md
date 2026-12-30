# Administrador de tareas para macOS

Una app nativa para Mac que imita el **Administrador de tareas de Windows 10**, pero con los datos reales de tu Mac.

> **Este proyecto se hizo con [Claude](https://claude.com/claude-code), por diversión.** Es un experimento personal:
> el diseño, el plan y el código se trabajaron con Claude Code. No es un producto, no tiene soporte ni garantías y no
> está afiliado a Microsoft, Apple ni Anthropic.

## Qué incluye

- **Procesos:** aplicaciones y procesos en segundo plano, con opción de finalizar tareas.
- **Rendimiento:** gráficas en vivo de CPU (con temperatura), memoria, disco, red y GPU.
- **Inicio, Usuarios, Detalles y Servicios:** versiones sencillas de las pestañas de Windows.
- **Historial de aplicaciones:** la pestaña está por fidelidad visual.
- **Vista compacta**, como el "Menos detalles" de Windows.

## Descargar

Baja el `.zip` más reciente desde [**Releases**](https://github.com/IsaacAvila29/administrador-tareas/releases/latest).
Necesitas una Mac con Apple Silicon (M1 o posterior) y macOS 14 o posterior.

1. Descomprime el archivo y mueve **Administrador de tareas** a la carpeta Aplicaciones.
2. Ábrela. macOS la va a bloquear la primera vez, porque la app no está notarizada por Apple.
3. Ve a **Ajustes del Sistema → Privacidad y seguridad**, busca el aviso de la app y elige **Abrir de todos modos**.

Si prefieres no abrir una app sin notarizar, puedes compilarla tú con los pasos de abajo.

## Requisitos para compilar

- macOS 14 o posterior. Está pensada para Apple Silicon (se diseñó para un M1).
- Swift 6 (Xcode o las Command Line Tools).

## Compilar y abrir

```bash
./scripts/bundle.sh
open "build/Administrador de tareas.app"
```

La app se firma de forma ad-hoc, sin certificado de desarrollador de Apple.

## Tests

```bash
./scripts/test.sh
```

El script usa las rutas de las Command Line Tools.

## Notas

- La temperatura del CPU se lee con una API privada de macOS, así que podría dejar de funcionar en otra versión del
  sistema.
- El diseño y los planes que se siguieron con Claude están en [`docs/superpowers`](docs/superpowers).

---

Hecho con Claude, por diversión, por [IsaacAvila29](https://github.com/IsaacAvila29).
