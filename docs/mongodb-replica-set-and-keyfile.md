# MongoDB replica set & keyfile

This project runs MongoDB as a **single-node replica set** (`rs0`) with `--auth` and a shared **keyfile**. Both are required for Debezium CDC to work.

## Why a replica set is required

Debezium captures changes through **MongoDB Change Streams**, and Change Streams are built on the **oplog** (`local.oplog.rs`) - the log MongoDB writes on the primary and replays on secondaries.

A **standalone** `mongod` has no oplog, so MongoDB refuses to open a Change Stream. Without a replica set, inserts, updates and deletes in `bookstore.book` and `bookstore.author` would never reach Elasticsearch.

You do not need multiple servers for this. A **one-member** replica set creates an oplog and elects itself primary, which is all Change Streams need:

```javascript
rs.initiate({
  _id: "rs0",
  members: [{ _id: 0, host: "mongodb:27017" }]
})
```

The member host must be `mongodb:27017` (the Compose service name), not `localhost` - Debezium and other containers discover members from the replica set config, and `localhost` would point them back at themselves.

`mongodb/mongo-entrypoint.sh` does this automatically on first start.

## What the keyfile is

The **keyfile** is a shared secret used for **internal authentication between replica set members**. MongoDB requires it whenever `--auth` is combined with `--replSet`, so an untrusted node cannot join the set and receive the oplog.

It is **not** the credential your application uses. Those are separate:

| Mechanism | Used by | This project |
| --- | --- | --- |
| Keyfile | `mongod` <-> `mongod` | `mongodb/keyfile` |
| Username / password | Debezium, `mongosh`, apps | `admin` / `AdminDb_Pass1` |

Generating a new keyfile does not change the `admin` password.

## How to generate a keyfile

Requirements: a random string of roughly 6-1024 characters from the base64 character set, in a file readable only by its owner.

```bash
cd ~/Projects/elasticsearch-mongodb

openssl rand -base64 756 > mongodb/keyfile
chmod 400 mongodb/keyfile
```

Without OpenSSL:

```bash
head -c 756 /dev/urandom | base64 > mongodb/keyfile
chmod 400 mongodb/keyfile
```

`chmod 400` matters - `mongod` refuses to start if the keyfile is group- or world-readable (`permissions on /data/keyfile are too open`). The entrypoint copies the file to `/data/keyfile` inside the container and re-applies `400` there.

If you ever run more than one member, **every member needs the identical file**:
```bash
scp mongodb/keyfile user@mongo2:/path/to/keyfile
chmod 400 /path/to/keyfile # on each host
```

### Apply a new keyfile

Changing the secret while keeping the old data volume leaves internal auth in a broken state, so reset the volumes:

```bash
docker compose down -v
./scripts/start.sh
```

### Verify

```bash
# should print 1 and show one PRIMARY member
docker exec -it em-mongodb mongosh -u admin -p AdminDb_Pass1 \
--authenticationDatabase admin --eval 'rs.status().ok'
docker logs em-mongodb | tail -n 30
```

### keyfile problems show up here
The committed `mongodb/keyfile` is a demo secret. Generate your own for anything shared, and keep it out of version control.