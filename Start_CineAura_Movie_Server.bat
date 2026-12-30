@echo off
title CineAura 1080p/4K Movie Server
cd /d "%~dp0"
echo Starting CineAura Studio + Auto Live Tunnel (C:\Users\INET\Videos)...
start "" http://127.0.0.1:8787
python admin_panel\server.py
pause
