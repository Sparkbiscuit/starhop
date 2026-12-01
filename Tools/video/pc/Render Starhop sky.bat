@echo off
title Starhop sky render
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0render.ps1"
if errorlevel 1 if not errorlevel 2 pause
