"""Ajusta los archivos de Android que genera `flutter create` para Forja.

Se ejecuta en GitHub Actions antes de compilar el APK:
- minSdk 26 (Health Connect) y compileSdk 37 como mínimo (plugin health 14)
- desugaring de Java (flutter_local_notifications)
- Java 17
- firma de release con la clave de Forja (android/app/forja.jks)
Falla con un mensaje claro si la plantilla no tiene la forma esperada.
"""

import re
import sys
from pathlib import Path

app = Path("android/app/build.gradle.kts")
props = Path("android/gradle.properties")

if not app.exists():
    sys.exit("No existe android/app/build.gradle.kts: ¿se ejecutó flutter create?")

s = app.read_text(encoding="utf-8")
original = s


def sub(pattern: str, repl: str, text: str, what: str, count: int = 0) -> str:
    new, n = re.subn(pattern, repl, text, count=count, flags=re.M)
    if n == 0:
        print(f"AVISO: no encontré {what}", file=sys.stderr)
    return new


# minSdk y compileSdk
s = sub(r"^([ \t]*)minSdk\s*=.*$", r"\1minSdk = 26", s, "minSdk")
s = sub(r"^([ \t]*)compileSdk\s*=.*$",
        r"\1compileSdk = maxOf(flutter.compileSdkVersion, 37)", s, "compileSdk")

# Java 17
s = re.sub(r"JavaVersion\.VERSION_\d+", "JavaVersion.VERSION_17", s)
s = re.sub(r"JvmTarget\.JVM_\d+", "JvmTarget.JVM_17", s)

# Desugaring
if "isCoreLibraryDesugaringEnabled" not in s:
    s = sub(r"^([ \t]*)compileOptions\s*\{",
            r"\1compileOptions {\n\1    isCoreLibraryDesugaringEnabled = true",
            s, "compileOptions", count=1)

# Firma de release
if 'create("release")' not in s:
    signing = (
        '    signingConfigs {\n'
        '        create("release") {\n'
        '            storeFile = file("forja.jks")\n'
        '            storePassword = "forja-personal-2026"\n'
        '            keyAlias = "forja"\n'
        '            keyPassword = "forja-personal-2026"\n'
        '        }\n'
        '    }\n\n'
    )
    s = sub(r"^([ \t]*)buildTypes\s*\{", signing + r"\1buildTypes {", s,
            "buildTypes", count=1)
s = s.replace('signingConfig = signingConfigs.getByName("debug")',
              'signingConfig = signingConfigs.getByName("release")')

# Dependencia de desugaring
if "desugar_jdk_libs" not in s:
    s += ('\ndependencies {\n'
          '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
          '}\n')

app.write_text(s, encoding="utf-8")

# compileSdk 37 aunque la versión de AGP no la conozca todavía
p = props.read_text(encoding="utf-8") if props.exists() else ""
if "suppressUnsupportedCompileSdk" not in p:
    p += "\nandroid.suppressUnsupportedCompileSdk=37\n"
    props.write_text(p, encoding="utf-8")

# El análisis "lint vital" de algunos plugins (camera_android_camerax) falla
# por un error interno de lint en la compilación de release: se desactiva.
root = Path("android/build.gradle.kts")
if root.exists():
    r = root.read_text(encoding="utf-8")
    if "lintVital" not in r:
        r += (
            "\n// Forja: lint vital desactivado (falla por un error interno de lint)\n"
            "subprojects {\n"
            "    tasks.configureEach {\n"
            "        if (name.startsWith(\"lintVital\")) enabled = false\n"
            "    }\n"
            "}\n"
        )
        root.write_text(r, encoding="utf-8")
else:
    print("AVISO: no existe android/build.gradle.kts", file=sys.stderr)

print("---- android/app/build.gradle.kts ajustado ----")
print(s)
required = ["minSdk = 26", "isCoreLibraryDesugaringEnabled = true",
            'getByName("release")', "desugar_jdk_libs"]
missing = [r for r in required if r not in s]
if missing:
    sys.exit(f"Faltan ajustes en build.gradle.kts: {missing}")
