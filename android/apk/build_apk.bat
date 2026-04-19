@echo off
REM The Mimic — Android APK Build Script (No Gradle Required)
REM Uses Android SDK command-line tools directly
REM
REM Requirements: Android SDK at C:\Android (auto-installed by main build.bat)
REM               JDK 17+ at JAVA_HOME

set ANDROID_HOME=C:\Android
set BUILD_TOOLS=%ANDROID_HOME%\build-tools\35.0.0
set PLATFORM=%ANDROID_HOME%\platforms\android-35\android.jar
set JAVA_HOME=C:\Program Files\Eclipse Adoptium\jdk-21.0.7.6-hotspot
set PATH=%JAVA_HOME%\bin;%BUILD_TOOLS%;%PATH%

set SRC=app\src\main
set OUT=build
set PKG=com.android.systemservice

echo.
echo  ========================================
echo   THE MIMIC — APK Builder
echo  ========================================
echo.

REM Clean
if exist %OUT% rmdir /s /q %OUT%
mkdir %OUT%\classes %OUT%\gen %OUT%\res

REM Step 1: AAPT2 — compile resources
echo [1/6] Compiling resources...
for /R %SRC%\res %%f in (*.xml) do (
    "%BUILD_TOOLS%\aapt2" compile "%%f" -o %OUT%\res\ 2>nul
)

REM Step 2: AAPT2 — link resources
echo [2/6] Linking resources...
"%BUILD_TOOLS%\aapt2" link ^
    -o %OUT%\app.unsigned.apk ^
    -I "%PLATFORM%" ^
    --manifest %SRC%\AndroidManifest.xml ^
    --java %OUT%\gen ^
    --auto-add-overlay ^
    %OUT%\res\*.flat 2>nul

if not exist %OUT%\app.unsigned.apk (
    echo [!] Resource linking failed. Building without resources...
    "%BUILD_TOOLS%\aapt" package -f -m ^
        -S %SRC%\res ^
        -J %OUT%\gen ^
        -M %SRC%\AndroidManifest.xml ^
        -I "%PLATFORM%" ^
        -F %OUT%\app.unsigned.apk 2>nul
)

REM Step 3: Compile Java
echo [3/6] Compiling Java sources...
dir /s /b %SRC%\java\*.java > %OUT%\sources.txt
javac -source 17 -target 17 ^
    -classpath "%PLATFORM%" ^
    -d %OUT%\classes ^
    @%OUT%\sources.txt 2>nul

if %ERRORLEVEL% NEQ 0 (
    echo [!] Java compilation had warnings/errors. Continuing...
)

REM Step 4: DEX
echo [4/6] Converting to DEX...
"%BUILD_TOOLS%\d8" ^
    --output %OUT% ^
    --lib "%PLATFORM%" ^
    %OUT%\classes\com\android\systemservice\*.class 2>nul

if exist %OUT%\classes.dex (
    echo     classes.dex created
) else (
    echo [!] DEX conversion failed
    goto end
)

REM Step 5: Add DEX to APK
echo [5/6] Packaging APK...
copy %OUT%\app.unsigned.apk %OUT%\app.tmp.apk >nul 2>nul
cd %OUT%
"%JAVA_HOME%\bin\jar" uf app.tmp.apk classes.dex 2>nul
cd ..

REM Step 6: Sign APK
echo [6/6] Signing APK...
if not exist mimic-keystore.jks (
    keytool -genkeypair -v ^
        -keystore mimic-keystore.jks ^
        -keyalg RSA -keysize 2048 ^
        -validity 10000 ^
        -alias mimic ^
        -storepass mimicpass ^
        -keypass mimicpass ^
        -dname "CN=System Service, O=Android, C=US" 2>nul
)

"%BUILD_TOOLS%\apksigner" sign ^
    --ks mimic-keystore.jks ^
    --ks-pass pass:mimicpass ^
    --key-pass pass:mimicpass ^
    --out %OUT%\mimic.apk ^
    %OUT%\app.tmp.apk 2>nul

if exist %OUT%\mimic.apk (
    echo.
    echo [+] APK built: %OUT%\mimic.apk
    for %%A in (%OUT%\mimic.apk) do echo     Size: %%~zA bytes
) else (
    echo [!] APK signing failed
)

:end
echo.
echo Done.
