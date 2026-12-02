require("module-alias/register");

const app = require("express")();
require("./router")(app);

const database = require("@common/database");
const dressing = require("@common/dressing");
const mariadb = require("@common/mariadb");
const redis = require("@common/redis");
const logger = require("@common/logger");
const config = require("@config/host");

async function start() {
    database.init();
    dressing.init();
    mariadb.init();
    await redis.init();

    app.listen(config.apiPort, "127.0.0.1", () => {
        logger.info(`API server started PORT=${config.apiPort}`);
    });
}

start().catch((err) => {
    logger.fatal(err);
    process.exit(1);
});
