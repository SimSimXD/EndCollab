@echo off
echo ========================================
echo  Firebase App Distribution
echo ========================================
echo.

echo [1/3] Building APK...
flutter build apk --no-tree-shake-icons
if errorlevel 1 goto error

echo [2/3] Uploading to Firebase and getting link...

:: Run the command and save ALL output to a temporary file
firebase appdistribution:distribute build\app\outputs\flutter-apk\app-release.apk --app "1:510139646394:android:d8e4fc5fd24d5a6e8d9d83" --groups "gps-testers" --release-notes "Update %DATE% %TIME%" > dist_output.txt 2>&1

:: Check if the command succeeded
if errorlevel 1 (
    type dist_output.txt
    goto error
)

:: Display success message and FIND the tester link in the output
echo ✅ Upload Successful!
echo.
echo --- Looking for Tester Link ---
findstr /C:"testerapps" dist_output.txt
echo --------------------------------
echo.

:: Clean up the temp file
del dist_output.txt

echo [3/3] Process Complete.
echo.
echo Next Steps:
echo 1. The link is printed above (look for 'testerapps').
echo 2. Copy and share it with your testers via WhatsApp/Telegram/Email.
echo 3. Testers MUST log in with their Google account to access it.
echo.
pause
exit /b 0

:error
echo ❌ Distribution failed!
echo Check the errors printed above.
pause
exit /b 1