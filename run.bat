@echo off
echo Checking GitHub for updates...
git pull origin main

echo Starting Minecraft Server...
java -Xms16G -Xmx16G -jar paper-1.21.11-132.jar --nogui
pause