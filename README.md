# KASBIT Portal - Android app (shows the KASBIT Student Portal)

The portal address is the single line portalUrl in lib/config.dart.

## Put these files on GitHub (replace EVERYTHING in the repository)
Cleanest way (needs Git on your PC). Open a terminal INSIDE this unzipped folder:

    git init
    git add .
    git commit -m "KASBIT Portal app"
    git branch -M main
    git remote add origin https://github.com/mohsintechie/kasbit_app.git
    git push -u origin main --force

--force makes the repository contain exactly these files (old demo files disappear).

Without Git: on GitHub delete the old files first (open each file or folder > ... > Delete), then Add file > Upload files and drag in
the contents of this folder INCLUDING the hidden .github folder (Windows: View > Show > Hidden items).

## Check before you build
Repository root must show: .github, assets, ci, lib, store, pubspec.yaml, README.md, PLAY_STORE.md
lib must contain only: config.dart and main.dart
.github/workflows/build.yml must start with: name: Build KASBIT Portal APK

## Build
Actions tab -> the newest run -> when green, Artifacts -> kasbit-apk-build-<number> -> unzip -> KASBIT-Portal-build<number>.apk.
The build fails with a clear message if old files are still there.

## On the phone
The app is named "KASBIT Portal" (package pk.edu.kasbit.portal). The old test app "kasbit_app" is a DIFFERENT app: uninstall it,
otherwise you can open the old one by mistake.

## Push notifications
See PUSH_SETUP.md (Firebase project, server settings, scheduled job, tests). The build enables them automatically when
firebase/google-services.json exists.
