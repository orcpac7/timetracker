# Readme

- Temporarily using for Dev Notes

Datasource issue (Wheels.DataSourceNotFound in Docker) is fixed. Cause: the SQLite JDBC jar was installed into a Lucee version folder that CommandBox didn't use. The Dockerfile now downloads it to /opt/lib, and lucee.json sets app.libDirs=/opt/lib/. Engine is pinned to Lucee 5.4.8.2 in lucee.json (app.cfengine). Keep these in lucee.json, not on the `box server start` command line: CommandBox writes command-line args back into the config file and overwrites the app block.

- Run: `docker compose up -d --build`, then open http://localhost:8080