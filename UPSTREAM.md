# Integración de DS4Trackpad

Origen: https://github.com/scrntprcrz/DS4Trackpad

Árbol consultado: `f9405a7fedf997bf56dbb369fa6fa706afa04c39`.

Los siguientes blobs se verificaron con `git hash-object` antes de integrar. Los siete primeros archivos permanecen intactos dentro de `Sources/DS4Predictive/OriginalTrackpad/`.

| Archivo | Git blob SHA original |
|---|---|
| GestureFeedback.swift | d9ef775e141764d5b806cec941ffe75e249c3c39 |
| MouseController.swift | bee2d9275100c9832314275be0080ee3949364ef |
| PointerMotion.swift | 9e5dbc720c84d20d1903cf3938f2035ece909bb3 |
| Preferences.swift | 94bda2920edc8e87d7fa140681f8deff5d183ce1 |
| SettingsView.swift | 17027224a6118816070376101912de991d21939a |
| TouchReport.swift | 64aece8186bc24bb3c53cdb60047841f407c530d |
| TouchpadController.swift | bfe9f329165531f997b65217b12a55d0fd316579 |
| DualShockService.swift (antes del cambio) | 5e98e58c31b51af09a761285d1949ae9ed31b867 |
| OriginalTests/main.swift | 05ab7fbbe733fb547b8f89a0ed346cd9651e7023 |
| OriginalTests/Gestures/Fakes.swift | a62ccdd9ba6fc0b5a30598bb6ee7dcd02cccd84d |
| OriginalTests/Gestures/main.swift | 5f83c0e7d8fc4c6032dfbc128578194f77d148a4 |
| OriginalTests/Motion/main.swift | 93b68771b009f95751e204239dd5422a7407f7c9 |

Únicas adiciones a `DualShockService.swift`:

```diff
     private let mode = CFRunLoopMode.commonModes.rawValue
+    var onInputReport: ((UInt32, [UInt8]) -> Void)?
```

```diff
         touchpad.update(report)
+        onInputReport?(id, bytes)
```

El nuevo `AccessoryApp` conecta esa salida a `DS4Report` y `ButtonRouter`. Elimina la implementación de ratón alternativa y la segunda instancia de IOHIDManager de la versión anterior. El router del teclado ya no procesa OPTIONS. Las preferencias y el panel de ajustes originales se conectan al mismo servicio. La aplicación conserva la arquitectura de accesorio con NSStatusItem y añade un NSPanel no activable para el teclado.

Para ejecutar las pruebas originales: `./scripts/test-trackpad.sh`.
