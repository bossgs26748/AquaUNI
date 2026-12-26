"""Ajusta el proyecto Android que genera `flutter create` (se ejecuta en GitHub Actions)."""
import re
import shutil
from pathlib import Path

app = Path("android/app")

# ---- AndroidManifest: nombre, permisos ----
man = app / "src/main/AndroidManifest.xml"
s = man.read_text()
s = re.sub(r'android:label="[^"]*"', 'android:label="AquaUNI"', s, count=1)
permisos = (
    '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    '    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n'
    '    <uses-permission android:name="android.permission.VIBRATE"/>\n'
)
if "android.permission.INTERNET" not in s:
    s = s.replace("<application", permisos + "    <application", 1)
man.write_text(s)

# ---- Gradle: desugaring (lo pide flutter_local_notifications) ----
kts = app / "build.gradle.kts"
groovy = app / "build.gradle"
if kts.exists():
    g = kts.read_text()
    if "isCoreLibraryDesugaringEnabled" not in g:
        g = g.replace("compileOptions {", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(g)
elif groovy.exists():
    g = groovy.read_text()
    if "coreLibraryDesugaringEnabled" not in g:
        g = g.replace("compileOptions {", "compileOptions {\n        coreLibraryDesugaringEnabled true", 1)
        g += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(g)

# ---- Icono de la app ----
for d in ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"]:
    src = Path(f"assets/icon/ic_launcher_{d}.png")
    dst = app / f"src/main/res/mipmap-{d}/ic_launcher.png"
    if src.exists() and dst.parent.exists():
        shutil.copy(src, dst)

print("Android listo:", man.read_text().count("uses-permission"), "permisos")
