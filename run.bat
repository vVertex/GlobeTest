@echo off
echo Checking GitHub for updates...
git pull origin main

echo Starting Minecraft Server...
java -Xms8G -Xmx8G -jar paper-1.21.11-132.jar --nogui
pause