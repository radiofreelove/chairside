# iOS and iPadOS App

`apps/chairside_app` targets `IPHONEOS_DEPLOYMENT_TARGET = 17.0` and `TARGETED_DEVICE_FAMILY = "1,2"` (`com.readchairside.app`, Home Screen name `Chairside`, US App Store only). It uses `cupertino_ui: ^1.1.8`, `cryptography: ^2.9.0`, `pdf: ^3.14.0`, zero `Podfile`, and zero third-party native iOS plugins over a frozen single-file `ios/Runner/AppDelegate.swift` locked in `config/ios_host_lock.json`.
