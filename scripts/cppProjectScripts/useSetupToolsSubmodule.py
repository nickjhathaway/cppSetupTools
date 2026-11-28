#!/usr/bin/env python3
"""Switches a project from a copied setup.py + scripts/ to cppSetupTools as a git submodule.

Removes the copied setup.py and scripts/ (git rm), adds cppSetupTools as a submodule at cppSetupTools/ checked out at
--ref, writes a setup.py that runs cppSetupTools/setup.py, and points configure.py at cppSetupTools/scripts.
The changes are staged, not committed.
"""

import argparse, os, re, stat, subprocess, sys
sys.path.append(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "setUpScripts"))
from genFuncs import genHelper

defaultUrl = "https://github.com/nickjhathaway/cppSetupTools.git"


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--project", type=str, required=True, help="the project's top directory (a git repository)")
    parser.add_argument("--ref", type=str, required=True, help="the cppSetupTools tag or commit to check out")
    parser.add_argument("--url", type=str, default=defaultUrl, help="the cppSetupTools repository, default " + defaultUrl)
    return parser.parse_args()


def git(projectDir, *args):
    return subprocess.run(["git"] + list(args), cwd=projectDir, check=True,
                          stdout=subprocess.PIPE, universal_newlines=True).stdout


def convertConfigure(configureFnp):
    """replaces configure.py's sys.path lines for the copied scripts/ with ones for cppSetupTools/scripts"""
    with open(configureFnp) as f:
        content = f.read()
    oldLines = re.compile(r'^sys\.path\.append\("scripts/pyUtils"\)\nsys\.path\.append\("scripts/setUpScripts"\)\n', re.M)
    if not oldLines.search(content):
        raise Exception(configureFnp + " doesn't have the expected lines\n"
                        'sys.path.append("scripts/pyUtils")\nsys.path.append("scripts/setUpScripts")\n'
                        "so it needs to be changed by hand to use:\n" + genHelper.setupToolsScriptsPathStr())
    content = oldLines.sub(lambda m: genHelper.setupToolsScriptsPathStr(), content, count=1)
    content = re.sub(r'^#!/usr/bin/env python2?\n', "#!/usr/bin/env python3\n", content, count=1)
    with open(configureFnp, "w") as f:
        f.write(content)


def main():
    args = parse_args()
    projectDir = os.path.abspath(args.project)
    if subprocess.run(["git", "rev-parse", "--git-dir"], cwd=projectDir, stdout=subprocess.DEVNULL,
                      stderr=subprocess.DEVNULL).returncode != 0:
        sys.exit(projectDir + " is not a git repository")
    if git(projectDir, "status", "--porcelain", "--untracked-files=no").strip():
        sys.exit(projectDir + " has uncommitted changes, commit or stash them first")
    if os.path.exists(os.path.join(projectDir, "cppSetupTools")):
        sys.exit(os.path.join(projectDir, "cppSetupTools") + " already exists")
    for needed in ["setup.py", "configure.py", "scripts"]:
        if not os.path.exists(os.path.join(projectDir, needed)):
            sys.exit(os.path.join(projectDir, needed) + " doesn't exist, this doesn't look like a project with copied set up scripts")

    # check configure.py can be converted before changing anything
    configureFnp = os.path.join(projectDir, "configure.py")
    with open(configureFnp) as f:
        configureContent = f.read()
    if 'sys.path.append("scripts/pyUtils")\nsys.path.append("scripts/setUpScripts")\n' not in configureContent:
        sys.exit(configureFnp + " doesn't have the expected scripts/ sys.path lines, convert it by hand")

    print("adding cppSetupTools as a submodule from " + args.url + " at " + args.ref)
    subprocess.run(["git", "submodule", "add", args.url, "cppSetupTools"], cwd=projectDir, check=True)
    git(os.path.join(projectDir, "cppSetupTools"), "checkout", "-q", args.ref)
    git(projectDir, "add", "cppSetupTools")

    print("removing the copied setup.py and scripts/")
    git(projectDir, "rm", "-r", "-q", "setup.py", "scripts")
    leftover = os.path.join(projectDir, "scripts")
    if os.path.exists(leftover):
        print("  note: " + leftover + " still has untracked files (e.g. __pycache__), they can be deleted")

    print("writing setup.py and updating configure.py")
    setupFnp = os.path.join(projectDir, "setup.py")
    with open(setupFnp, "w") as f:
        f.write(genHelper.mkSetupFileStr())
    os.chmod(setupFnp, os.stat(setupFnp).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    convertConfigure(configureFnp)
    git(projectDir, "add", "setup.py", "configure.py")

    print("\ndone, the changes are staged but not committed:")
    print(git(projectDir, "status", "--short"))
    print("still to update by hand: README install steps and Dockerfiles (git clone --recursive), "
          "and CI checkouts (actions/checkout with submodules: true)")


if __name__ == "__main__":
    main()
