java -Xms8G -Xmx8G -jar paper-1.21.11-132.jar --nogui

echo Saving configuration changes to GitHub...
git add .
git commit -m "Auto-backup: Server stopped at %date% %time%"
git push origin main
echo Backup complete!
pause