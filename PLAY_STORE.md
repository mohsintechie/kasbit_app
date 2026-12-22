# Publishing KASBIT Portal on Google Play

## 0. Decide once, before the first upload
- Application id: pk.edu.kasbit.portal  (set in .github/workflows/build.yml, APPLICATION_ID). It can never be changed after upload.
- App name on Play: KASBIT Portal.  Category: Education.  Price: Free.

## 1. Developer account
- One-time fee: US$25.  Choose the account type first:
  * Organization (university): needs a free D-U-N-S number (can take up to 30 days); not subject to the closed-test rule.
  * Personal: no D-U-N-S, but a closed test with at least 12 testers for 14 continuous days is required before production.
- Check the current rules in Play Console Help before paying; Google changes them.

## 2. Upload key (once, on your PC)
    keytool -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
Keep upload.jks and its passwords in a safe place (never upload them to GitHub files).
Convert to text for GitHub:
  Windows PowerShell:  [Convert]::ToBase64String([IO.File]::ReadAllBytes("upload.jks")) | Set-Clipboard
  Linux/Mac:           base64 -w0 upload.jks
GitHub repository -> Settings -> Secrets and variables -> Actions -> New repository secret. Add four secrets:
  KEYSTORE_BASE64    (the text above)
  KEYSTORE_PASSWORD  (the keystore password)
  KEY_ALIAS          upload
  KEY_PASSWORD       (the key password)
When Play App Signing is on (default), Google keeps the real app-signing key; if the upload key is ever lost, Google can reset it.

## 3. Build
NOTE: .github/workflows/build.yml now builds the TEST APK only. When you are ready to publish, replace its content with store/build-for-play.yml.txt (it adds the signed bundle).
Push to main -> Actions -> "Build APK and Play Store bundle" -> download
  kasbit-aab-for-google-play  (app-release.aab)  -> upload this to Play Console
  kasbit-apk-for-testing      (app-release.apk)  -> quick install on a phone
Without the four secrets the bundle is signed with the public debug key and Google Play will reject it.

## 4. Play Console checklist
- Store listing: texts below; icon store/icon-512.png; feature graphic store/feature-graphic-1024x500.png; at least 2 phone screenshots (take them on your phone).
- Privacy policy URL (required): https://YOUR-PORTAL-ADDRESS/Privacy   (page added to the portal; fill in the contact details first).
- App access: give Google a working test student account (ID + password) and explain "sign in with a student ID". Reviewers cannot see the app without it.
- Data safety form: see section 6.   Content rating questionnaire: answer honestly (no violence, no ads, etc.).
- Target audience: students 18+ (or 13+ if you have younger students) - answer truthfully.
- Ads: No.   Government app: answer truthfully.
- Release: Testing > Closed testing (or Production) > create release > upload the .aab.

## 5. Store listing text (edit freely)
Name (max 30):   KASBIT Portal
Short description (max 80):
  Check attendance, results, courses and registration for KASBIT students.
Full description:
  KASBIT Portal is the official student portal of Khadim Ali Shah Bukhari Institute of Technology, now on your phone.

  Sign in with your Student ID and password to:
  - View your attendance for every course and exam session
  - See your provisional transcript, results and CGPA
  - Check your registered courses and recent faculty activity
  - See the registration schedule, last dates and your registration status
  - Post an application to a university department and read the reply

  The app is for enrolled KASBIT students. An internet connection is required.

## 6. Data safety form (draft - you are responsible for the final answers)
- Does the app collect or share user data?  Collects: yes.  Shares with third parties: no.
- Data types handled:
    Personal info: Name, User IDs (student ID)       - purpose: App functionality, Account management
    Photos and videos: profile photo shown from university records (not taken from the phone)
    Files and docs: optional attachment the student chooses for an application - purpose: App functionality
    Other user-generated content: application subject and text
- Data encrypted in transit: Yes (HTTPS).
- Users can request data deletion: Yes, through the university offices (see the privacy policy contact).
- No advertising SDKs, no analytics SDKs in this app.
