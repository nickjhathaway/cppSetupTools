#!/usr/bin/env python3

import shutil, os, argparse, sys, stat, time, platform
sys.path.append(os.path.join(os.path.dirname(os.path.dirname(__file__)), "pyUtils"))
from utils import Utils
from color_text import ColorText as CT


class ProjectUpdater():
    def __init__(self, externalLoc, numCores, setupFrom, projectDir = "./"):
        self.numCores = numCores
        #make sure not to take all cores or more than the amount of cores available
        if not self.numCores or self.numCores > Utils.num_cores():
            self.numCores = Utils.num_cores()
        if self.numCores == Utils.num_cores():
            self.numCores -= 1
        self.externalLoc = os.path.abspath(externalLoc)
        self.projectDir = os.path.abspath(projectDir)
        self.setupFrom = os.path.abspath(setupFrom)
    
    def remakeNJHseqProject(self, subProjectDir):
        makeCmd = ""
        cmd =   """
                if [ -f .git ]; then git pull; fi
                && if [ -f .gitmodules ]; then git submodule init && git submodule update; fi
                && ./configure.py -externalLibDir {EXT_LOC} 
                && ./setup.py --compfile compfile.mk --outMakefile makefile-common.mk --overWrite  
                && make clean && make -j {NUMCORES} 
                && if [ -d $(make printInstallDir) ]; then rm -rf $(make printInstallDir); fi
                && mkdir -p $(make printInstallDir)
                && make -j {NUMCORES} install""".format(EXT_LOC = self.externalLoc, NUMCORES = self.numCores)
        cmd = cmd + makeCmd
        cmd = " ".join(cmd.split())
        Utils.run_in_dir(cmd, subProjectDir)
    
    def remakeNJHseqProjects(self, dirs):
        """
            Remake dirs in the project directory
        """
        installed = []
        failed = []
        nonExistent = []
        for dir in dirs:
            dir = os.path.join(self.projectDir, dir)
            if os.path.exists(dir):
                try:
                    self.remakeNJHseqProject(dir)
                    installed.append(dir)
                except Exception as inst:
                    print(inst)
                    failed.append(dir)
            else:
                nonExistent.append(dir)
        #installed
        for d in installed:
            print(CT.green + "Updated " + d + CT.reset)
        #failed
        for d in failed:
            print(CT.red + "Failed to update " + d + CT.reset)
        #didn't exist
        for d in nonExistent:
            print(CT.cyan + os.path.basename(d) + " doesn't exist in " + self.projectDir + ", skipped" + CT.reset)
            
    def reatchHeadAndPull(self, subModuleDir, branch):
        cmds = "cd " + os.path.join(self.projectDir, subModuleDir) + " && git checkout " + branch + " && git pull"
        Utils.run(cmds)
