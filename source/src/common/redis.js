const util = require("node:util");
const redis = require("redis");
const dbConfig = require("@config/database");
const logger = require("@common/logger");

let client = null;

async function init() {
    if (client && client.isOpen) return client;

    client = redis.createClient({
        socket: {
            host: "127.0.0.1",
            port: 6379,
            reconnectStrategy: (retries) => Math.min(retries * 500, 5000)
        }
    });

    client.on("error", (err) => {
        logger.error("Redis connection error");
        logger.error(err);
    });

    try {
        await client.connect();
        logger.info("Redis connected at 127.0.0.1:6379 (no password)");
        return client;
    } catch (err) {
        logger.error("Could not connect to Redis at 127.0.0.1:6379. Start Redis with ./run.sh first.");
        throw err;
    }
}

function instance() {
    if (!client || !client.isReady) throw Error("Redis is not connected");
    return client;
}

async function getKey(format, ...params) {
    const key = util.format(format, ...params);
    let value = await instance().get(key);
    if (value && !isNaN(value)) value = parseInt(value);
    return value;
}

async function setKey(format, data, expireDate) {
    const key = util.format(format.key, ...format.params);
    await instance().set(key, data);
    if (expireDate && expireDate > 0) await instance().expire(key, expireDate);
}

module.exports = { init, instance, getKey, setKey };
