#!/usr/bin/env python3
import subprocess as sp, sys
if sys.argv[1]=='python':
    sys.exit(sp.call(['uv','run','python','-m','pytest','-q']))
print('Building before CTest',flush=True)
if sp.call(['cmake','--build','build']):
    sys.exit('BUILD FAILED. Skipping CTest.')
print('Build passed. Starting CTest',flush=True)
sys.exit(sp.call(['ctest','--test-dir','build','--output-on-failure','--no-tests=error']))
