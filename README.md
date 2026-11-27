# Saldo de viaje para iPhone

Prototipo SwiftUI para iOS 17 o posterior. El botón «Leer tarjeta» abre la sesión NFC de iOS y consulta el saldo de tarjetas de transporte MIFARE DESFire compatibles con el lector Android. Si solo se puede leer el saldo principal, muestra ese importe y aclara que falta el crédito. La consulta es de solo lectura y funciona localmente.

## Compilar y descargar el IPA desde Windows

Esta vía usa un servidor macOS de GitHub y requiere que estos archivos estén en la raíz de un repositorio de GitHub. Se puede usar un repositorio privado con minutos de Actions disponibles.

1. Subí el contenido del paquete de código fuente, incluida la carpeta oculta `.github`. Asegurate de que `.github/workflows/ios.yml` esté en la rama por defecto.
2. En GitHub, abrí **Actions → Compilar Saldo de viaje para iOS → Run workflow**.
3. Si termina correctamente, descargá el artefacto **Saldo-de-viaje-iOS-sin-firmar**. El ZIP de GitHub contiene el `.ipa` compilado para iPhone (arm64).
4. El flujo ejecuta las pruebas de saldo y comprueba que el paquete incluya el aviso de uso NFC. Para instalarlo todavía hay que firmar la app con el perfil de Apple correspondiente.

La versión iOS consulta saldo y crédito, muestra número y marca probable, guarda el historial local, detecta posibles transbordos, permite anotar buses y agrupar partes de un pasaje, y genera informes JSON. El informe iOS tiene un formato propio. Admite importar TXT de TagInfo con saldo legible. Las ubicaciones aproximadas y la captura técnica exhaustiva de Android siguen pendientes.

## Instalar una compilación de desarrollo con NFC

Con acceso a un equipo del Apple Developer Program y a una Mac con Xcode:

1. Instalá [XcodeGen](https://github.com/yonaskolb/XcodeGen) y ejecutá `xcodegen generate` desde esta carpeta. Abrí `SaldoViajeIOS.xcodeproj`.
2. En **Signing & Capabilities**, elegí el equipo habilitado, activá la firma automática y verificá que figure **Near Field Communication Tag Reading**. Si el identificador de la app está ocupado, elegí uno disponible para ese equipo.
3. Conectá el iPhone, aceptá la conexión de confianza y activá **Modo de desarrollador** si iOS lo solicita. Elegí el iPhone como destino en Xcode y pulsá **Run**. Xcode registra el dispositivo y firma la app con el perfil de desarrollo. [Instalación con Xcode](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).
4. En el iPhone, abrí **Saldo de viaje**, tocá **Leer tarjeta** y acercá la tarjeta al borde superior. Compará el resultado con el lector de Android.

Sin una Mac, usá la vía de xtool de la sección siguiente con un equipo habilitado. Con una cuenta Apple personal gratuita podés compilar el archivo, pero el perfil de esa cuenta no autoriza la función de lectura NFC.

## Preparar el entorno de xtool

- En Windows, xtool requiere [WSL 2 y una distribución Linux](https://learn.microsoft.com/windows/wsl/install). La [guía de xtool](https://xtool.sh/documentation/xtool/installation-linux/) cubre Swift, la conexión USB del iPhone, el SDK de iOS que se extrae de Xcode y la configuración de firma.
- Apple habilita NFC Tag Reading para equipos inscritos. Para instalar esta variante y probarla, usá un equipo que tenga esa capacidad, un perfil de desarrollo para el iPhone de prueba y el modo Desarrollador del teléfono. [Capacidades de firma de iOS](https://developer.apple.com/help/account/reference/supported-capabilities-ios/).
- Esta carpeta contiene el código fuente. En la PC actual WSL y el SDK de iOS no están instalados. La compilación, la firma y la lectura física quedan por verificar.

## Compilar xtool con NFC habilitado

La revisión analizada de xtool no relaciona el permiso de firma NFC con la capacidad oficial del identificador de la app. El parche local agrega esa relación con NFC_TAG_READING, la capacidad de [App Store Connect](https://developer.apple.com/documentation/appstoreconnectapi/capabilitytype). Apple sigue validando qué perfiles pueden usarla.

En Linux o WSL con las dependencias de xtool instaladas, colocá el repositorio de xtool como carpeta hermana de saldo-ios y ejecutá:

```sh
git clone https://github.com/xtool-org/xtool.git
cd xtool
git checkout 9f7663744778d9b9449ab3fcee9170b0d1e55eaf
git apply --check ../saldo-ios/xtool-nfc.patch
git apply ../saldo-ios/xtool-nfc.patch
swift build -c release --product xtool
cd ../saldo-ios
../xtool/.build/release/xtool setup
../xtool/.build/release/xtool dev build
```

Para probar en un teléfono, conectalo a WSL y usá `../xtool/.build/release/xtool dev` con la cuenta del equipo habilitado. Comprobá que el perfil emitido y la app firmada incluyan el permiso de lectura NFC en formato TAG. Abrí la app, tocá «Leer tarjeta», acercá una sola tarjeta y compará el importe con Android. Probá al menos una Jaha y una Más.

Las pruebas del cálculo se pueden ejecutar con `swift test` en un entorno con Swift, sin iPhone ni cuenta Apple. Incluyen un saldo con crédito, una respuesta NFC dividida en varias partes y una lectura parcial sin crédito.
