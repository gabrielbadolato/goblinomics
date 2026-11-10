@echo off
rem Instalador do Goblinomics (addon do WoW: Forever).
rem O que este arquivo faz, e nada alem disto:
rem   1. acha a pasta _forever_ do World of Warcraft;
rem   2. cria Interface\AddOns\Goblinomics e baixa os arquivos do addon de
rem      https://gabrielbadolato.github.io/goblinomics/addon/
rem   3. cria uma tarefa agendada do Windows que confere os precos a cada 5 minutos.
rem Para desfazer: rode desagendar.bat na pasta do addon e apague a pasta.
setlocal
set "BASE=https://gabrielbadolato.github.io/goblinomics/addon/"
set "TAREFA=Goblinomics - atualizar precos"
set "JOGO="
set "FALHA=0"
echo.
echo Goblinomics - instalador
echo ========================
echo.
echo Aviso: o addon e feito com cuidado e carinho, mas e oferecido como esta,
echo sem suporte e sem garantia. O uso e por conta, risco e responsabilidade
echo de quem instala. Para desistir, feche esta janela agora.
echo.
pause
echo.
where curl >nul 2>nul
if errorlevel 1 goto sem_curl

rem Onde o Battle.net anotou a instalacao, e depois os lugares mais comuns.
for /f "tokens=2,*" %%a in ('reg query "HKLM\SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft" /v InstallPath 2^>nul ^| findstr /i "InstallPath"') do call :testar "%%b"
for /f "tokens=2,*" %%a in ('reg query "HKLM\SOFTWARE\Blizzard Entertainment\World of Warcraft" /v InstallPath 2^>nul ^| findstr /i "InstallPath"') do call :testar "%%b"
call :testar "%ProgramFiles(x86)%\World of Warcraft"
call :testar "%ProgramFiles%\World of Warcraft"
for %%d in (C D E F G) do call :testar "%%d:\World of Warcraft"
for %%d in (C D E F G) do call :testar "%%d:\Games\World of Warcraft"
for %%d in (C D E F G) do call :testar "%%d:\Jogos\World of Warcraft"
for %%d in (C D E F G) do call :testar "%%d:\Battle.net\World of Warcraft"
if defined JOGO goto achou

echo Nao achei a pasta do WoW: Forever sozinho.
echo Vai abrir uma janela: escolha a pasta "_forever_" que fica dentro da pasta
echo do World of Warcraft. Para saber onde ela esta: no Battle.net, engrenagem
echo ao lado de "Jogar", "Mostrar no Explorer".
echo.
for /f "usebackq delims=" %%p in (`powershell -NoProfile -Command "$f = (New-Object -ComObject Shell.Application).BrowseForFolder(0, 'Escolha a pasta _forever_ do World of Warcraft', 0, 0); if ($f) { $f.Self.Path }"`) do call :testar "%%p"
if not defined JOGO goto sem_pasta

:achou
set "DEST=%JOGO%\Interface\AddOns\Goblinomics"
echo Pasta do jogo: %JOGO%
echo Instalando em: %DEST%
echo.
if not exist "%DEST%\" mkdir "%DEST%"
if not exist "%DEST%\" goto sem_escrita

for %%f in (atualizar.bat silencioso.vbs agendar.bat desagendar.bat LEIA-ME.txt) do call :baixar %%f
if "%FALHA%"=="1" goto sem_rede
call "%DEST%\atualizar.bat"
if errorlevel 1 goto sem_rede
if not exist "%DEST%\Goblinomics.toc" goto sem_rede

schtasks /create /f /tn "%TAREFA%" /sc minute /mo 5 /st 00:00 /tr "wscript.exe \"%DEST%\silencioso.vbs\"" >nul
if errorlevel 1 goto sem_tarefa

echo.
echo Pronto. O Goblinomics esta instalado e os precos serao conferidos
echo sozinhos a cada 5 minutos.
echo.
echo No jogo: na tela de personagens, botao AddOns, confira se "Goblinomics"
echo esta marcado. Se o jogo ja estava aberto, feche e abra de novo.
echo Os precos sao da casa de leiloes da Horda, ruleset Normal.
echo.
pause
exit /b 0

rem :testar <pasta>  Aceita a propria _forever_, a pasta do World of Warcraft,
rem uma irma (_retail_ e afins) ou algo dentro dela (Interface\AddOns).
:testar
if defined JOGO goto :eof
if "%~1"=="" goto :eof
call :ver "%~1"
call :ver "%~1\_forever_"
call :ver "%~1\..\_forever_"
call :ver "%~1\.."
call :ver "%~1\..\.."
goto :eof

:ver
if defined JOGO goto :eof
for %%i in ("%~1\.") do set "CAND=%%~fi"
for %%i in ("%CAND%") do set "NOME=%%~nxi"
if /i not "%NOME%"=="_forever_" goto :eof
if not exist "%CAND%\" goto :eof
set "JOGO=%CAND%"
goto :eof

rem :baixar <arquivo>  Um download que falha nao apaga o que ja existia.
:baixar
curl -fsS --max-time 60 -o "%DEST%\%~1.novo" "%BASE%%~1"
if errorlevel 1 goto b_falhou
move /y "%DEST%\%~1.novo" "%DEST%\%~1" >nul
echo Goblinomics: %~1 baixado.
goto :eof
:b_falhou
if exist "%DEST%\%~1.novo" del "%DEST%\%~1.novo"
echo Goblinomics: nao consegui baixar %~1.
set "FALHA=1"
goto :eof

:sem_curl
echo Este Windows nao tem o programa "curl" (vem no Windows 10 e 11 atualizados).
echo Use o zip do site e siga o LEIA-ME.txt.
goto fim_com_erro
:sem_pasta
echo Nao foi escolhida uma pasta "_forever_". Nada foi instalado.
goto fim_com_erro
:sem_escrita
echo Nao consegui criar a pasta do addon. Nada foi instalado.
goto fim_com_erro
:sem_rede
echo.
echo Nao consegui baixar todos os arquivos. Confira a internet e rode de novo.
goto fim_com_erro
:sem_tarefa
echo.
echo O addon foi instalado, mas nao consegui criar a tarefa de atualizacao.
echo Os precos ficam parados ate rodar o agendar.bat da pasta do addon.
goto fim_com_erro
:fim_com_erro
echo.
pause
exit /b 1
