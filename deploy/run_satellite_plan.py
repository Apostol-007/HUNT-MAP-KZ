"""Run migration of the existing published satellite cells, not legacy downloads."""
import os
args=["/usr/bin/python3","/opt/qaz-trail/migrate_satellite_v2.py"]
os.execv(args[0],args)
