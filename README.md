# KASBIT Student App (Flutter)
Local build: install Flutter, then in this folder run:
  flutter create --platforms=android --project-name kasbit_app --org pk.edu.kasbit .
  flutter pub get
  flutter run                      # device/emulator
  flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
Cloud build: push to GitHub (main) and download the "kasbit-apk" artifact from the Actions run.
lib/api.dart is MOCK: any Student ID with a non-empty password signs in.
