@echo off
title CineAura 24x7 Cloud Studio
cd /d "%~dp0"
echo Starting CineAura 24x7 Cloud Studio (http://127.0.0.1:8787)...
start "" http://127.0.0.1:8787
python admin_panel\server.py
pause
