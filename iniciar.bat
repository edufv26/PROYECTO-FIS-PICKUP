@echo off
setlocal EnableExtensions
chcp 65001 >nul
title TESE Pickup
set "ROOT=%~dp0"
cd /d "%ROOT%"

if /I "%~1"=="ayuda" goto :help
if /I "%~1"=="apk" goto :build_apk
if /I "%~1"=="instalar-apk" goto :install_apk
if /I "%~1"=="nuevo" goto :new_database
if /I "%~1"=="pruebas" goto :run_tests
if not "%~1"=="" (
  echo Opcion desconocida: %~1
  goto :help
)
goto :start_web

:check_tools
where node >nul 2>nul || (echo Falta Node.js 20 o superior. & exit /b 1)
node -e "if (Number(process.versions.node.split('.')[0]) < 20) process.exit(1)" >nul 2>nul
if errorlevel 1 (echo Se requiere Node.js 20 o superior. & exit /b 1)
where npm >nul 2>nul || (echo No se encontro npm. Reinstala Node.js. & exit /b 1)
where flutter >nul 2>nul || if exist "C:\flutter\bin\flutter.bat" set "PATH=%PATH%;C:\flutter\bin"
where flutter >nul 2>nul || (echo Falta Flutter. Instala Flutter y agrega C:\flutter\bin al PATH. & exit /b 1)
exit /b 0

:install_backend
if exist "%ROOT%backend\node_modules\serverless\bin\serverless.js" exit /b 0
echo Instalando dependencias del backend...
pushd "%ROOT%backend"
call npm ci
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" exit /b %RESULT%
exit /b 0

:install_flutter
if exist "%ROOT%web-admin\.dart_tool\package_config.json" exit /b 0
echo Preparando dependencias Flutter...
pushd "%ROOT%web-admin"
call flutter pub get
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" exit /b %RESULT%
exit /b 0

:start_web
call :check_tools
if errorlevel 1 exit /b 1
call :install_backend
if errorlevel 1 exit /b 1
call :install_flutter
if errorlevel 1 exit /b 1

powershell -NoProfile -Command "if (Test-NetConnection 127.0.0.1 -Port 5432 -InformationLevel Quiet) { exit 0 } else { exit 1 }" >nul 2>nul
if errorlevel 1 (
  echo PostgreSQL no esta disponible en el puerto 5432.
  echo Inicia PostgreSQL y verifica backend\src\db.js antes de continuar.
  pause
  exit /b 1
)

powershell -NoProfile -Command "try { $r = Invoke-RestMethod -Uri 'http://127.0.0.1:3000/health' -TimeoutSec 2; if ($r.estado -eq 'ok' -and $r.baseDatos -eq 'conectada') { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>nul
if not errorlevel 1 goto :api_ready

echo Iniciando el backend en una ventana aparte...
start "Backend TESE Pickup (no cerrar)" /D "%ROOT%backend" cmd /k "npm start"
echo Esperando a que la API y PostgreSQL esten listas...
for /L %%I in (1,1,20) do (
  powershell -NoProfile -Command "try { $r = Invoke-RestMethod -Uri 'http://127.0.0.1:3000/health' -TimeoutSec 2; if ($r.estado -eq 'ok' -and $r.baseDatos -eq 'conectada') { exit 0 } else { exit 1 } } catch { exit 1 }" >nul 2>nul
  if not errorlevel 1 goto :api_ready
  timeout /t 2 /nobreak >nul
)
echo La API no respondio correctamente. Revisa la ventana del backend y PostgreSQL.
pause
exit /b 1

:api_ready
echo Backend listo. Abriendo el panel web en Chrome...
pushd "%ROOT%web-admin"
call flutter run -d chrome
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%

:build_apk
call :check_tools
if errorlevel 1 exit /b 1
where java >nul 2>nul || (echo Falta Java. Instala un JDK compatible con Android Gradle. & exit /b 1)

if not defined ANDROID_HOME if defined ANDROID_SDK_ROOT set "ANDROID_HOME=%ANDROID_SDK_ROOT%"
if not defined ANDROID_HOME if exist "%LOCALAPPDATA%\Android\Sdk\platforms" set "ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk"
if not defined ANDROID_HOME (
  echo No se encontro Android SDK.
  echo Instala Android Studio, agrega Android SDK y Command-line Tools desde SDK Manager,
  echo configura ANDROID_HOME o ANDROID_SDK_ROOT y acepta las licencias con:
  echo   flutter doctor --android-licenses
  exit /b 1
)
set "ANDROID_SDK_ROOT=%ANDROID_HOME%"
set "ANDROID_CLI=%ANDROID_HOME%\cmdline-tools\latest\bin\android.exe"
if not exist "%ANDROID_CLI%" (
  echo Faltan Android SDK Command-line Tools.
  echo Instala "Android SDK Command-line Tools (latest)" desde Android Studio ^> SDK Manager.
  exit /b 1
)

echo Aceptando licencias de Android SDK si hace falta...
call flutter doctor --android-licenses
if errorlevel 1 (
  echo No se aceptaron las licencias requeridas por Android SDK.
  exit /b 1
)
if not exist "%ANDROID_HOME%\platform-tools\adb.exe" (
  "%ANDROID_CLI%" --no-metrics --sdk="%ANDROID_HOME%" sdk install platform-tools
  if errorlevel 1 exit /b 1
)
if not exist "%ANDROID_HOME%\platforms\android-36\android.jar" (
  "%ANDROID_CLI%" --no-metrics --sdk="%ANDROID_HOME%" sdk install platforms/android-36
  if errorlevel 1 exit /b 1
)
if not exist "%ANDROID_HOME%\build-tools\36.0.0\aapt.exe" (
  "%ANDROID_CLI%" --no-metrics --sdk="%ANDROID_HOME%" sdk install build-tools/36.0.0
  if errorlevel 1 exit /b 1
)
if not exist "%ANDROID_HOME%\ndk\28.2.13676358\source.properties" (
  "%ANDROID_CLI%" --no-metrics --sdk="%ANDROID_HOME%" sdk install ndk/28.2.13676358
  if errorlevel 1 exit /b 1
)

call :install_flutter
if errorlevel 1 exit /b 1
echo Generando APK release del panel de cafeterias...
pushd "%ROOT%web-admin"
call flutter build apk --release
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
  popd
  echo No se pudo compilar el APK. Ejecuta flutter doctor -v para ver el requisito faltante.
  exit /b %RESULT%
)
if not exist "build\app\outputs\flutter-apk\app-release.apk" (
  popd
  echo Flutter termino sin generar app-release.apk.
  exit /b 1
)
if not exist "%ROOT%dist" mkdir "%ROOT%dist"
copy /y "build\app\outputs\flutter-apk\app-release.apk" "%ROOT%dist\TESE-Pickup-Panel.apk" >nul
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" (
  echo No se pudo copiar el APK a dist.
  exit /b %RESULT%
)
echo APK listo para compartir o analizar con Android Studio:
echo   %ROOT%dist\TESE-Pickup-Panel.apk
exit /b 0

:install_apk
where adb >nul 2>nul || (echo Falta adb. Instala Android Platform-Tools y agrega platform-tools al PATH. & exit /b 1)
if not exist "%ROOT%dist\TESE-Pickup-Panel.apk" (
  echo Primero genera el APK con: iniciar.bat apk
  exit /b 1
)
adb install -r "%ROOT%dist\TESE-Pickup-Panel.apk"
exit /b %ERRORLEVEL%

:run_tests
call :check_tools
if errorlevel 1 exit /b 1
call :install_backend
if errorlevel 1 exit /b 1
call :install_flutter
if errorlevel 1 exit /b 1

echo Revisando sintaxis de JavaScript...
for /R "%ROOT%backend\src" %%F in (*.js) do (
  node --check "%%F"
  if errorlevel 1 exit /b 1
)

echo Ejecutando pruebas Flutter...
pushd "%ROOT%web-admin"
call flutter test ..\qa\flutter_tests\auth_tese_test.dart ..\qa\flutter_tests\kds_stock_test.dart
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
  popd
  exit /b %RESULT%
)
call flutter analyze --no-fatal-infos
set "RESULT=%ERRORLEVEL%"
if not "%RESULT%"=="0" (
  popd
  exit /b %RESULT%
)
echo Compilando panel web release...
call flutter build web --release
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" exit /b %RESULT%
echo Pruebas y compilacion completadas.
exit /b 0

:new_database
echo ATENCION: esta opcion elimina y vuelve a crear la base tese_pickup.
set /p "CONFIRMACION=Escribe BORRAR para continuar: "
if /I not "%CONFIRMACION%"=="BORRAR" (
  echo Operacion cancelada; no se modifico la base de datos.
  exit /b 1
)
call :check_tools
if errorlevel 1 exit /b 1
call :install_backend
if errorlevel 1 exit /b 1
pushd "%ROOT%backend"
call npm run crear-bd
set "RESULT=%ERRORLEVEL%"
popd
if not "%RESULT%"=="0" exit /b %RESULT%
goto :start_web

:help
echo Uso:
echo   iniciar.bat             Comprueba PostgreSQL e inicia backend y panel web.
echo   iniciar.bat apk         Genera dist\TESE-Pickup-Panel.apk.
echo   iniciar.bat instalar-apk Instala el APK generado en un Android conectado.
echo   iniciar.bat nuevo       Recrea la base de datos tras confirmacion explicita.
echo   iniciar.bat pruebas     Ejecuta pruebas, analisis y compilacion web.
exit /b 0
