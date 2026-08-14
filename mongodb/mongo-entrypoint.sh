#!/usr/bin/env bash
set -euo pipefail

KEYFILE=/data/keyfile
cp /scripts/keyfile "${KEYFILE}"
chmod 400 "${KEYFILE}"
chown mongodb:mongodb "${KEYFILE}" 2>/dev/null || true

mongo_eval() {
  if mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin \
      --eval 'db.adminCommand({ ping: 1 })' >/dev/null 2>&1; then
    mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin --eval "$1"
  else
    mongosh --quiet --eval "$1"
  fi
}

echo "===> Starting mongod (replica set rs0 + auth)"
mongod --replSet rs0 --bind_ip_all --port 27017 --keyFile "${KEYFILE}" --auth &
MONGO_PID=$!

cleanup() {
  kill "${MONGO_PID}" 2>/dev/null || true
}
trap cleanup EXIT

echo "===> Waiting for mongod to accept connections"
for i in $(seq 1 90); do
  if mongosh --quiet --eval 'db.adminCommand({ ping: 1 })' >/dev/null 2>&1 \
      || mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin \
               --eval 'db.adminCommand({ ping: 1 })' >/dev/null 2>&1; then
      break
  fi
  if [[ "$i" -eq 90 ]]; then
    echo "Mongod did not become ready" >&2
    exit 1
  fi
  sleep 10
done

echo "===> Initiating replica set if needed"
mongo_eval '
  try {
    rs.status();
    print("Replica set already initialized");
  } catch (e) {
    rs.initiate({
      _id: "rs0",
      members: [{_id: 0, host: "mongodb:27017" }]
    });
    print("Replica set initiated");
  }
'

echo "===> Waiting for PRIMARY"
for i in $(seq 1 90); do
  if mongosh --quiet --eval 'quit(rs.isMaster().ismaster ? 0 : 1)' >/dev/null 2>&1 \
      || mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin \
               --eval 'quit(rs.isMaster().ismaster ? 0 : 1)' >/dev/null 2>&1; then
      break
  fi
  sleep 2
done

if [[ "$i" -eq 90 ]]; then
    echo "MongoDB did not become PRIMARY" >&2
    exit 1
fi

echo "===> Ensuring admin user exists"
if ! mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin \
    --eval 'db.adminCommand({ ping: 1 })' >/dev/null 2>&1; then
  mongosh --quiet --eval '
    db.getSiblingDB("admin").createUser({
      user: "admin",
      pwd: "AdminDb_Pass1",
      roles: [{ role: "root", db: "admin" }]
    });
    print("Created admin user");
  '
else
  echo "admin user already present"
fi

echo "===> Seeding database"
mongosh --quiet -u admin -p AdminDb_Pass1 --authenticationDatabase admin /scripts/seed.js

echo "===> MongoDB ready"
trap - EXIT
wait "${MONGO_PID}"