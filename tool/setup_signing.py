"""يضيف مفتاح التوقيع الثابت لملف build.gradle(.kts) اللي بيولّده flutter create.

يتشغل في GitHub Actions بعد فك تشفير signing/novasat-release.jks.enc
إلى android/app/novasat-release.jks. كلمة السر بتتقري وقت البناء من SIGNING_PASSWORD.
"""
import pathlib
import sys

kts = pathlib.Path("android/app/build.gradle.kts")
groovy = pathlib.Path("android/app/build.gradle")

if kts.exists():
    path = kts
    block = """    signingConfigs {
        create("release") {
            storeFile = file("novasat-release.jks")
            storePassword = System.getenv("SIGNING_PASSWORD")
            keyAlias = "novasat"
            keyPassword = System.getenv("SIGNING_PASSWORD")
        }
    }

    buildTypes {"""
    debug_refs = ['signingConfig = signingConfigs.getByName("debug")']
    release_ref = 'signingConfig = signingConfigs.getByName("release")'
elif groovy.exists():
    path = groovy
    block = """    signingConfigs {
        release {
            storeFile file("novasat-release.jks")
            storePassword System.getenv("SIGNING_PASSWORD")
            keyAlias "novasat"
            keyPassword System.getenv("SIGNING_PASSWORD")
        }
    }

    buildTypes {"""
    debug_refs = ["signingConfig = signingConfigs.debug", "signingConfig signingConfigs.debug"]
    release_ref = "signingConfig = signingConfigs.release"
else:
    sys.exit("android/app/build.gradle(.kts) not found")

s = path.read_text()
if "novasat-release.jks" in s:
    print("signing already configured")
    sys.exit(0)
if "    buildTypes {" not in s:
    sys.exit("buildTypes block not found")
s = s.replace("    buildTypes {", block, 1)

replaced = False
for ref in debug_refs:
    if ref in s:
        s = s.replace(ref, release_ref)
        replaced = True
if not replaced:
    sys.exit("debug signingConfig line not found")

path.write_text(s)
print(f"release signing configured in {path}")
