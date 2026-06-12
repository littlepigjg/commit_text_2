#!/usr/bin/env python3
"""
Git Commit Message Fix Script (GitHub CLI version)
Replaces a wrong commit message in history by rebuilding the repo and pushing via gh.
"""

import os
import sys
import shutil
import subprocess
import tempfile
from pathlib import Path

def run(cmd, check=True, capture_output=False, **kwargs):
    """Run a shell command and handle errors."""
    try:
        if capture_output:
            result = subprocess.run(cmd, shell=True, check=check,
                                    capture_output=True, text=True, **kwargs)
            return result.stdout.strip()
        else:
            subprocess.run(cmd, shell=True, check=check, **kwargs)
    except subprocess.CalledProcessError as e:
        print(f"Error running command: {cmd}")
        if capture_output:
            print(e.stderr)
        sys.exit(1)

def main():
    print("=== Git Commit Message Fix Script (GitHub CLI version) ===\n")

    # 1. Check .git
    if not Path(".git").exists():
        print("Error: Current directory is not a Git repository!")
        input("Press Enter to exit...")
        sys.exit(1)

    # 2. Check gh
    if shutil.which("gh") is None:
        print("Error: GitHub CLI (gh) not found. Install: https://cli.github.com/")
        input("Press Enter to exit...")
        sys.exit(1)

    # 3. User inputs
    wrong_commit = input("Enter the wrong commit hash: ").strip()
    correct_message = input("Enter the correct commit message: ").strip()
    new_repo_name = input("Enter the new repository name: ").strip()

    # 4. Validate wrong commit exists
    try:
        run(f'git cat-file -e "{wrong_commit}^{{commit}}"', capture_output=True)
    except SystemExit:
        print(f"Error: commit {wrong_commit} does not exist!")
        input("Press Enter to exit...")
        sys.exit(1)

    # 5. Gather Git info
    current_branch = run("git rev-parse --abbrev-ref HEAD", capture_output=True)
    wrong_hash = run(f"git rev-parse {wrong_commit}", capture_output=True)
    parent_hash = run(f"git rev-parse {wrong_commit}^^", capture_output=True)
    if not parent_hash:
        print(f"Error: {wrong_commit} is the first commit. Cannot proceed.")
        input("Press Enter to exit...")
        sys.exit(1)
    head_hash = run("git rev-parse HEAD", capture_output=True)

    print(f"\nCurrent branch: {current_branch}")
    print(f"Wrong commit: {wrong_hash}")
    print(f"Parent commit: {parent_hash}")
    print(f"HEAD: {head_hash}")

    # 6. Get commit list from parent..HEAD (reverse order)
    commits = run(f"git rev-list --reverse {parent_hash}..{head_hash}", capture_output=True).split()
    if not commits:
        print("Error: No commits to process.")
        input("Press Enter to exit...")
        sys.exit(1)
    print(f"Processing {len(commits)} commits.\n")

    # 7. Prepare new repo path
    parent_dir = Path.cwd().parent
    new_repo_path = parent_dir / new_repo_name
    if new_repo_path.exists():
        print(f"Warning: {new_repo_path} exists, removing...")
        shutil.rmtree(new_repo_path)
    new_repo_path.mkdir(parents=True, exist_ok=True)

    # 8. Checkout parent and copy files
    old_repo_path = Path.cwd()
    run(f"git checkout {parent_hash}")
    # Copy all except .git and this script itself
    script_name = Path(__file__).name
    for item in old_repo_path.iterdir():
        if item.name == ".git" or item.name == script_name:
            continue
        dest = new_repo_path / item.name
        if item.is_dir():
            shutil.copytree(item, dest, dirs_exist_ok=True)
        else:
            shutil.copy2(item, dest)

    # 9. Initialize new repo
    os.chdir(new_repo_path)
    run("git init")
    run("git add .")
    run(f'git commit -m "Initial commit from {parent_hash}"')

    # 10. Apply patches commit by commit
    prev_hash = parent_hash
    wrong_fixed = False

    for current_hash in commits:
        print(f"Processing commit {current_hash} ...")
        patch_file = Path(tempfile.gettempdir()) / f"patch_{current_hash}.diff"

        # Generate patch from old repo
        os.chdir(old_repo_path)
        run(f"git diff {prev_hash} {current_hash} > \"{patch_file}\"")

        # Apply patch in new repo
        os.chdir(new_repo_path)
        run(f"git apply \"{patch_file}\" --allow-empty")
        run("git add .")

        if current_hash == wrong_hash:
            # Commit with corrected message
            run(f'git commit -m "{correct_message}"')
            print("Committed with corrected message")
            wrong_fixed = True
        else:
            # Get original commit message
            os.chdir(old_repo_path)
            orig_msg = run(f'git log -1 --format=%B {current_hash}', capture_output=True)
            os.chdir(new_repo_path)
            run(f'git commit -m "{orig_msg}"')
            print(f"Committed {current_hash} with original message")

        # Clean up patch
        patch_file.unlink(missing_ok=True)
        prev_hash = current_hash

    if not wrong_fixed:
        print("Warning: wrong commit not found in range.")

    # 11. Create GitHub repo and push
    print(f"\nCreating GitHub remote repository: {new_repo_name}")
    visibility = input("Repository visibility (public/private) [default public]: ").strip().lower()
    if visibility not in ("public", "private"):
        visibility = "public"

    os.chdir(new_repo_path)
    run(f"git branch -M {current_branch}")
    run(f'gh repo create "{new_repo_name}" --{visibility} --source . --push --remote origin')

    # 12. Done
    print("\n=== Script finished ===")
    print(f"New repo pushed to GitHub: https://github.com/your-username/{new_repo_name}")
    print(f"Local path: {new_repo_path}")
    print("Original repo unchanged.")
    os.chdir(old_repo_path)
    run(f"git checkout {current_branch}")
    input("Press Enter to exit...")

if __name__ == "__main__":
    main()