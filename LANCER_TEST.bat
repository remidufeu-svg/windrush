@echo off
rem Lance la branche de test de WINDRUSH sans toucher au jeu habituel ni a sa sauvegarde.
rem La sauvegarde normale est seulement lue : elle est copiee une fois dans "WINDRUSH TEST" (voir override.cfg).
setlocal
title WINDRUSH TEST
cd /d "%~dp0"
if not exist project.godot goto pas_extrait

set "NORMALE=%APPDATA%\Godot\app_userdata\WINDRUSH"
set "TEST=%APPDATA%\Godot\app_userdata\WINDRUSH TEST"
if exist "%TEST%\copie_faite.txt" goto godot
if not exist "%NORMALE%" goto godot
echo Copie de ta sauvegarde pour le test...
robocopy "%NORMALE%" "%TEST%" /E /XD logs cache videos screenshots studio shader_cache vulkan objectdb_snapshots >nul
if errorlevel 8 goto copie_ratee
rem reglages F4 : le jeu prend le fichier le plus recent, donc le tien remplace celui du projet
if exist "%NORMALE%\reglages.json" copy /y "%NORMALE%\reglages.json" "data\reglages.json" >nul
echo ok> "%TEST%\copie_faite.txt"

:godot
set "GODOT="
if exist godot_chemin.txt set /p GODOT=<godot_chemin.txt
if defined GODOT if exist "%GODOT%" goto import
echo Recherche de Godot 4.7 sur ce PC...
set "GODOT="
for /f "usebackq delims=" %%G in (`powershell -NoProfile -Command "$p = Get-Process Godot* -ErrorAction SilentlyContinue | Where-Object Path | Select-Object -First 1 -ExpandProperty Path; if ($p) { $p -replace '_console','' } else { $u = $env:USERPROFILE; $l = $env:LOCALAPPDATA; Get-ChildItem -Path @(($u + '\Desktop'), ($u + '\Downloads'), ($u + '\Documents'), ($l + '\Programs'), ($l + '\Microsoft\WinGet\Packages'), $env:ProgramFiles, 'C:\Godot') -Recurse -File -Filter 'Godot*4.7*.exe' -ErrorAction SilentlyContinue | Where-Object Name -notlike '*console*' | Select-Object -First 1 -ExpandProperty FullName }"`) do set "GODOT=%%G"
if defined GODOT goto import
echo.
echo Godot introuvable. Fais glisser Godot 4.7 (le .exe) dans cette fenetre, puis appuie sur Entree.
set /p GODOT=
if not defined GODOT goto pas_godot
set "GODOT=%GODOT:"=%"
if not exist "%GODOT%" goto pas_godot

:import
>godot_chemin.txt echo %GODOT%
echo Godot : %GODOT%
if exist import_fait.txt goto jeu
echo Premier lancement : preparation des images et des sons, plusieurs minutes. Laisse cette fenetre ouverte.
start "" /wait "%GODOT%" --headless --import --path .
if not exist .godot\global_script_class_cache.cfg goto import_rate
echo ok> import_fait.txt

:jeu
echo Lancement du jeu...
start "" "%GODOT%" --path .
exit /b 0

:pas_extrait
echo Le dossier n'est pas decompresse : clic droit sur le fichier ZIP, puis "Extraire tout".
pause
exit /b 1
:copie_ratee
echo La copie de la sauvegarde a echoue. Rien n'a ete modifie dans ton jeu habituel.
pause
exit /b 1
:pas_godot
echo Godot introuvable a cet endroit. Relance ce fichier pour reessayer.
pause
exit /b 1
:import_rate
echo La preparation a echoue. Envoie une capture de cette fenetre.
pause
exit /b 1
