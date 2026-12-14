FROM ortussolutions/commandbox:latest

WORKDIR /app

# Copy the app into the image; runtime compose will typically mount the host folder for live development.
COPY . /app

# Install SQLite JDBC driver so Lucee can use the sqlite `org.sqlite.JDBC` class
RUN mkdir -p /opt/lib \
 && curl -fsSL -o /opt/lib/sqlite-jdbc.jar https://repo1.maven.org/maven2/org/xerial/sqlite-jdbc/3.39.3.0/sqlite-jdbc-3.39.3.0.jar \
 && chmod 644 /opt/lib/sqlite-jdbc.jar

EXPOSE 8080

CMD ["box", "server", "start", "directory=/app/public", "serverConfigFile=/app/lucee.json", "port=8080", "host=0.0.0.0", "openbrowser=false", "console=true", "rewritesEnable=true"]
