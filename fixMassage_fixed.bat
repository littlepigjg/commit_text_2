@echo off
setlocal enabledelayedexpansion
REM Fix commit message (no Chinese to avoid encoding issues)

echo === Git Commit Message Fix Script (GitHub CLI version) ===
echo.

if not exist ".git" (
    echo Error: Current directory is not a Git repository!
    pause
    exit /b 1
)

where gh >nul 2>nul
if %0% neq 0 (
    echo Error: GitHub CLI (gh) not found. Install: https://cli.github.com/
    pause
    exit /b 1
)

set /p wrongCommit="Enter the wrong commit hash: "
set /p correctMessage="Enter the correct commit message: "
set /p newRepoName="Enter the new repository name: "

git cat-file -e "%%wrongCommit%%^^{commit}" 2>nul
if %0% neq 0 (
    echo Error: commit %%wrongCommit%% does not exist!
    pause
    exit /b 1
)

for /f %%%%i in ('git rev-parse --abbrev-ref HEAD') do set currentBranch=%%%%i
for /f %%%%i in ('git rev-parse %%wrongCommit%%') do set wrongHash=%%%%i
for /f %%%%i in ('git rev-parse %%wrongCommit%%^') do set parentHash=%%%%i
if "%%parentHash%%"=="" (
    echo Error: %%wrongCommit%% is the first commit. Cannot proceed.
    pause
    exit /b 1
)
for /f %%%%i in ('git rev-parse HEAD') do set headHash=%%%%i

echo Current branch: %%currentBranch%%
echo Wrong commit: %%wrongHash%%
echo Parent commit: %%parentHash%%
echo HEAD: %%headHash%%

set commitsFile=%C:\Users\admin\AppData\Local\Temp\1%\commits_list.txt
git rev-list --reverse %%parentHash%%..%%headHash%% > "%%commitsFile%%"
for /f %%%%i in ('type "%%commitsFile%%" | find /c /v ""') do set commitCount=%%%%i
if %%commitCount%% equ 0 (
    echo Error: No commits to process.
    pause
    exit /b 1
)
echo Processing %%commitCount%% commits.

set parentPath=%%~dp0..
set newRepoPath=%%parentPath%%\%%newRepoName%%
if exist "%%newRepoPath%%" (
    echo Warning: %%newRepoPath%% exists, removing...
    rmdir /s /q "%%newRepoPath%%"
)
mkdir "%%newRepoPath%%" 2>nul
echo New repo path: %%newRepoPath%%

echo Checking out parent commit %%parentHash%% and copying files...
git checkout %%parentHash%%
if %0% neq 0 (
    echo Error: checkout failed.
    pause
    exit /b 1
)
robocopy . "%%newRepoPath%%" /E /XD .git /XF "%%~nx0" /NFL /NDL /NJH /NJS /nc /ns /np >nul

pushd "%%newRepoPath%%"
git init
git add .
git commit -m "Initial commit from %%parentHash%%"
if %0% neq 0 (
    echo Error: init commit failed.
    popd
    pause
    exit /b 1
)
popd

set prevHash=%%parentHash%%
set isWrongFixed=0
set oldRepoPath=%D:\code\commit_text%

for /f "usebackq delims=" %%%%c in ("%%commitsFile%%") do (
    set currentHash=%%%%c
    echo Processing commit ^!currentHash^! ...
    set patchFile=%C:\Users\admin\AppData\Local\Temp\1%\patch_^!currentHash^!.diff
    git diff %%prevHash%% ^!currentHash^! > "^^!patchFile^^!"
    pushd "%%newRepoPath%%"
    git apply "^^!patchFile^^!" --allow-empty
    if ^!errorlevel^! neq 0 (
        echo Error: patch apply failed for ^!currentHash^!
        popd
        pause
        exit /b 1
    )
    git add .
    if "^^!currentHash^^!"=="%%wrongHash%%" (
        git commit -m "%%correctMessage%%"
        echo Committed with corrected message
        set isWrongFixed=1
    ) else (
        for /f "delims=" %%%%m in ('git -C "%%oldRepoPath%%" log -1 --format=%%%%B ^!currentHash^!') do set origMsg=%%%%m
        git commit -m "^^!origMsg^^!"
        echo Committed ^!currentHash^! with original message
    )
    del "^^!patchFile^^!" 2>nul
    popd
    set prevHash=^!currentHash^!
)

if %%isWrongFixed%% equ 0 (
    echo Warning: wrong commit not found in range.
)

echo.
echo Creating GitHub remote repository: %%newRepoName%%
set repoVisibility=
set /p repoVisibility="Repository visibility ^(public/private^) [default public]: "
if "%%repoVisibility%%"=="" set repoVisibility=public

pushd "%%newRepoPath%%"
git branch -M %%currentBranch%%
gh repo create "%%newRepoName%%" --%%repoVisibility%% --source "." --push --remote origin
if %0% neq 0 (
    echo Error: gh create/push failed.
    popd
    pause
    exit /b 1
)
popd

echo === Script finished ===
echo New repo pushed to GitHub: https://github.com/your-username/%%newRepoName%%
echo Local path: %%newRepoPath%%
echo Original repo unchanged.
cd /d "%%oldRepoPath%%"
git checkout %%currentBranch%%
pause
exit /b 0
