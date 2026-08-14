# elasticsearch-mongodb

Keeps the 'book' and 'author' collections in **MongoDB** as the source of truth and syncs every insert, update and delete into **Elasticsearch** in near real time using **Debezium CDC**. A small **Node.js** API searches the indices with a Vietnamese-friendly ICU analyzer.

Same architecture as `elasticsearch-postgres`, using MongoDB Change Streams instead of the Postgres WAL.

## Architecture

```text
+-----------------------+   Change Streams   +------------------+     +------------+
| MongoDB               | -----------------> | Debezium         | --> | Kafka      |
| book, author          | (replica set)      | source (Mongo)   |     | (KRaft)    |
+-----------------------+                    +------------------+     +------------+
                                                                            |
+-----------------------+                    +------------------+           |
| Node.js API           | <----------------- | Elasticsearch    | <---------+
| :3001                 |                    | sink             |
+-----------------------+                    | (upsert / delete)|
                                             +------------------+
```

MongoDB stays authoritative; Elasticsearch is a derived search projection. Inserts and updates become upserts keyed on 'id'; deletes arrive as tombstones and remove the document.

Change Streams require a replica set, so MongoDB runs as a single-node 'rs0' with a keyfile - see [docs/mongodb-replica-set-and-keyfile.md](docs/mongodb-replica-set-and-keyfile.md).

## Services and credentials

Ports are offset from `elasticsearch-postgres` so both stacks can run together.

| Service | Port | Credentials |
| --- | --- | --- |
| MongoDB | 27017 | admin / AdminDb_Pass1 (db bookstore, authSource=admin) |
| Elasticsearch | 9201 | admin / password |
| Kafka Connect | 8084 | - |
| Kafka | 9093 | (single node, KRaft) |
| Search API | 3001 | - |

## Quick start

Needs Docker, `curl`, `python3`, and ~4 GB free RAM.

```bash
cd ~/Projects/elasticsearch-mongodb
chmod +x scripts/*.sh mongodb/mongo-entrypoint.sh
./scripts/start.sh
```

`start.sh` installs `tools/requirements.txt` if needed, brings up the stack, creates the indices from `elasticsearch/indices/`, registers both connectors, and waits for the first CDC snapshot.

```bash
python3 tools/sync.py status # health, document counts, connector states
```

## Example endpoints

```bash
# API
curl http://localhost:3001/books
curl http://localhost:3001/authors
curl 'http://localhost:3001/books/search?q=hoa%20vàng'
curl 'http://localhost:3001/authors/search?q=nguyen%20nhat%20anh' # tone-insensitive
curl http://localhost:3001/books/1
```

# Elasticsearch directly (basic auth)
curl -u admin:password "http://localhost:9201/book/_search?pretty"
curl -u admin:password "http://localhost:9201/author/_search?pretty"

```bash
docker exec -it mongodb mongosh -u admin -p admindb_pass1 --authenticationDatabase admin bookstore \
--eval "db.author.insertOne({ _id: 6, id: 6, name: 'Tô Hoài', biography: 'Tác giả Dế Mèn phiêu lưu ký.', country: 'Việt Nam' })"
curl "http://localhost:3001/authors/search?q=tô%20hoài"
```

## Structure

```text
elasticsearch-mongodb/
├── docker-compose.yml              # MongoDB, Kafka (KRaft), Connect, Elasticsearch, API
├── api/                            # NodeJS search service
├── connect/Dockerfile              # Debezium Connect + Elasticsearch sink plugin
├── connect-config/                      
│   └── mongodb-source.json         # capture bookstore.book, bookstore.author
│   └── elasticsearch-sink.json     # unwraps Mongo events, routes topic -> index
├── elasticsearch/
│   ├── Dockerfile                  # ES 8 + analysis-icu + admin user
│   ├── config/elasticsearch.yml    
│   └── indices/                    # default.yml + one file per index
├── mongodb/
│   └── mongodb-entrypoint.sh       # replica set + auth + seed
│   └── keyfile                     
│   └── seed.js                     # sample documents
├── scripts/
│   ├── start.sh                    # one-command bring-up
│   └── wait-for.sh                 # HTTP readiness polling
├── tools/
│   └── requirements.txt            # PyYAML, requests
│   └── sync.py                     # create-indices / register-connectors / wait-snapshot / status
└── docs/
```

Index mappings are declared in `elasticsearch/indices/`. `default.xml` holds the analyzers and shared fields, and each `<name>.xml` is merged on top of it to create the index `<name>`. Names must match the collections, because the sink rewrites `bookstore.bookstore.<collection>` to `<collection>`.

## Stop / reset

```bash
docker compose down                # keep data
docker compose down -v             # wipe MongoDB, Elasticsearch and Kafka state
```

Use `down -v` before restarting if you previously ran this stack with Zookeeper + a broker.
With Zookeeper-era log directories will not start in KRaft mode.