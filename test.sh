#!/bin/bash

# End-to-end tests for ShopDB Liquibase migrations

set -e

NETWORK="test-network"
MYSQL_CONTAINER="mysql"
DB_NAME="ShopDB"
DB_USER="root"
DB_PASSWORD="P@ssw0rd"
CHANGELOG="task.sql"

# Always clean up containers and network
cleanup() {
    docker rm -f "$MYSQL_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# Run Liquibase command
run_liquibase() {
    docker run --rm \
        --network="$NETWORK" \
        -v "$(pwd):/repos" \
        --workdir /repos \
        -e INSTALL_MYSQL=true \
        -e LIQUIBASE_COMMAND_CHANGELOG_FILE="$CHANGELOG" \
        -e LIQUIBASE_COMMAND_USERNAME="$DB_USER" \
        -e LIQUIBASE_COMMAND_PASSWORD="$DB_PASSWORD" \
        -e LIQUIBASE_COMMAND_URL="jdbc:mysql://mysql:3306/$DB_NAME" \
        liquibase/liquibase \
        "$@"
}

# Run SQL test
run_sql_test() {
    local file="$1"

    echo "INFO: Running SQL test: $file"

    docker exec -i "$MYSQL_CONTAINER" \
        mysql -u "$DB_USER" -p"$DB_PASSWORD" "$DB_NAME" < "$file"
}

echo "INFO: Starting MySQL database server"

docker network create "$NETWORK"

docker run --name "$MYSQL_CONTAINER" \
    --network="$NETWORK" \
    --hostname mysql \
    -e MYSQL_ROOT_PASSWORD="$DB_PASSWORD" \
    -v "$(pwd):/scripts" \
    -d mysql:8.0-debian

echo "INFO: Waiting for MySQL to initialize"

for i in {1..60}; do
    if docker exec "$MYSQL_CONTAINER" \
        mysqladmin ping -h localhost -u "$DB_USER" -p"$DB_PASSWORD" --silent; then
        break
    fi

    if [ "$i" -eq 60 ]; then
        echo "ERROR: MySQL did not start in time"
        exit 1
    fi

    sleep 2
done

echo "INFO: Creating database"

docker exec "$MYSQL_CONTAINER" \
    mysql -u "$DB_USER" -p"$DB_PASSWORD" \
    < test-queries/1-create-database.sql

# --------------------------------------------------
# Version 0.0.1
# --------------------------------------------------

echo "INFO: Applying migration 0.0.1"

run_liquibase update --labels="0.0.1"

echo "INFO: Tagging version 0.0.1"

run_liquibase tag 0.0.1

run_sql_test test-queries/2-test-0.0.1.sql

# --------------------------------------------------
# Version 0.0.2
# --------------------------------------------------

echo "INFO: Applying migration 0.0.2"

run_liquibase update --labels="0.0.2"

echo "INFO: Tagging version 0.0.2"

run_liquibase tag 0.0.2

run_sql_test test-queries/3-test-0.0.2.sql

# --------------------------------------------------
# Version 0.0.3
# --------------------------------------------------

echo "INFO: Applying migration 0.0.3"

run_liquibase update --labels="0.0.3"

echo "INFO: Tagging version 0.0.3"

run_liquibase tag 0.0.3

run_sql_test test-queries/3-test-0.0.3.sql

# --------------------------------------------------
# Rollback to version 0.0.2
# --------------------------------------------------

echo "INFO: Rolling back to version 0.0.2"

run_liquibase rollback 0.0.2

run_sql_test test-queries/3-test-0.0.2.sql

# --------------------------------------------------
# Rollback to version 0.0.1
# --------------------------------------------------

echo "INFO: Rolling back to version 0.0.1"

run_liquibase rollback 0.0.1

run_sql_test test-queries/2-test-0.0.1.sql

echo "============================================"
echo "SUCCESS: All database migration tests passed!"
echo "============================================"