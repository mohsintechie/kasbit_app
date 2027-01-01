# Push notifications for new course content

What happens: a teacher posts material in the LMS -> within about a minute every student registered in that course gets a
notification ("<Course name>: New lecture: <title>"). Tapping it opens Courses/Open/<course> inside the app.

    Teacher posts (tblSharing)  ->  portal job, every minute  ->  Firebase Cloud Messaging  ->  student's phone

## A. Firebase project (once, free)
1. https://console.firebase.google.com -> Add project (name: KASBIT Portal). Analytics can stay off.
2. Project overview -> Add app -> Android. Android package name:  pk.edu.kasbit.portal   (must match exactly). App nickname: KASBIT Portal.
3. Download google-services.json and put it in the repository as  firebase/google-services.json  (keep the repo private).
4. Project settings (gear) -> Service accounts -> Generate new private key. A .json file downloads: this is the SERVER key.
   Copy it to the web server OUTSIDE every website folder, e.g.  D:\Source\secrets\firebase-service-account.json
   Give the portal's app pool identity (IIS AppPool\<pool name>) READ permission on that file. Never put it on GitHub or send it to anyone.

## How the queue works (same idea as the email service)
Every minute the job does two things:
1. New course material -> one row per student phone in dbo.NotificationQueue with Send = 0 (waiting).
2. Sends the waiting rows through Firebase and marks each row: 1 = sent, 2 = failed (a failed send is retried up to 3 times first).
Rows stay in the table for 60 days, so you can always see who was notified and what went wrong:
    SELECT Send, COUNT(*) FROM dbo.NotificationQueue GROUP BY Send;
    SELECT TOP 50 * FROM dbo.NotificationQueue ORDER BY QueueID DESC;
If Firebase is down, the rows simply stay at 0 and go out when it is back; nothing is lost.

## Using your existing email service instead of Task Scheduler (optional)
If that service already wakes up every minute, add this to its loop and skip section C. (.NET Framework, C#)
    ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
    using (var w = new System.Net.WebClient())
    {
        w.Headers["X-Job-Key"] = "YOUR-NotifyJobKey";
        w.UploadString("https://kasbitportal.kasbit.edu.pk/Jobs/Notify", "POST", "");
    }
Call it at most once every 30-60 seconds. Never both (Task Scheduler and the email service) at the same time.

## B. Server (portal)
1. Run SQL/PushNotifications.sql (creates dbo.DeviceTokens and dbo.NotifyState) in the same database as dbo.AppPages.
2. In the SERVER Web.config <appSettings> add:
       <add key="FcmServiceAccountFile" value="D:\Source\secrets\firebase-service-account.json" />
       <add key="NotifyJobKey" value="PUT-A-LONG-RANDOM-STRING-OF-24+-CHARACTERS-HERE" />
   (NotifyJobKey is the password of the job address; without it /Jobs/Notify answers 404.)
3. Upload the new KasbitPortal.zip files, rebuild and republish.

## C. Run the job every minute (Windows Task Scheduler on the server)
Create task -> "Run whether user is logged on or not" -> Trigger: daily, repeat every 1 minute for 1 day, restart daily
Action: Start a program
    Program:    powershell.exe
    Arguments:  -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -Method Post -Uri 'https://kasbitportal.kasbit.edu.pk/Jobs/Notify' -Headers @{'X-Job-Key'='YOUR-NotifyJobKey'} -UseBasicParsing | Out-Null"
The FIRST run only remembers the newest material (nothing old is announced). After that every new item is announced once.

## D. Build the app
Push the repository (with firebase/google-services.json) -> Actions builds the APK. The log line
"Firebase push notifications enabled" confirms the push build; "building WITHOUT push notifications" means the json is missing.

## E. Test
1. Install the new APK, sign in, tap Allow when asked to show notifications.
2. SELECT * FROM dbo.DeviceTokens  -> a row with the student's ID appears.
3. Send a test (PowerShell):
       Invoke-WebRequest -Method Post -Uri "https://kasbitportal.kasbit.edu.pk/Jobs/Test" -Headers @{"X-Job-Key"="YOUR-NotifyJobKey"} -Body @{studentId="1122"} -UseBasicParsing | Select -Expand Content
   Expected: phones: 1, sent: 1
4. Post material as a teacher in a course the student is registered in; wait 1-2 minutes.
5. Run the job by hand to see its report:  POST /Jobs/Notify  (same header). Example answer:
   new rows: 1, processed: 1, announced: 1, sent: 25, removed tokens: 0, failed: 0

## Troubleshooting
- Test says "phones: 0": the student has not signed in on the app since the push build, or notifications were refused (Android Settings -> Apps -> KASBIT Portal -> Notifications).
- "error: Web.config appSetting FcmServiceAccountFile ...": the path/permission of the service-account file is wrong.
- "Firebase rejected the credentials": the service account belongs to a different Firebase project than google-services.json.
- Nothing arrives but the job reports sent > 0: check the phone's battery saver / "restricted" app setting.
- Students who sign out stop receiving notifications on that phone; a different student signing in takes the phone over.
