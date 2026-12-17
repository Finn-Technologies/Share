"""PyInstaller entry point for FinnShare.exe (see .github/workflows/build.yml)."""
import sys

from finnshare.windows import main

sys.exit(main())
