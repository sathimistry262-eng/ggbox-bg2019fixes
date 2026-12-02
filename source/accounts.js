// List all accounts, or reset one account's password.
// Run from the project folder:
//   node accounts.js                      list accounts (id, email, nickname, last login)
//   node accounts.js <userId> <newPass>   set a new password for that account
//
// NOTE: passwords are stored as bcrypt hashes (one-way), the original passwords
// cannot be read back by anyone. Resetting is the only way to get in.
const path = require("path");
const mariadb = require("mariadb");

let bcrypt;
try { bcrypt = require("bcryptjs"); } catch (e) { bcrypt = require("bcrypt"); }

const dbConfig = require(path.join(__dirname, "src", "config", "database.json"));
const authConfig = require(path.join(__dirname, "src", "config", "auth.json"));

const [userId, newPassword] = process.argv.slice(2);

if (userId !== undefined && (!/^\d+$/.test(userId) || !newPassword)) {
    console.error("Usage: node accounts.js                    (list)\n       node accounts.js <userId> <newPassword>");
    process.exit(1);
}

const fmtDate = (ms) => (ms ? new Date(Number(ms)).toLocaleString() : "-");

(async () => {
    const conn = await mariadb.createConnection(dbConfig.mariadb);
    try {
        if (userId === undefined) {
            const rows = await conn.query(
                "SELECT a.userId, a.email, a.password, a.loginTime, u.nickName " +
                "FROM account a LEFT JOIN user u ON u.userId = a.userId ORDER BY a.userId");
            if (rows.length === 0) { console.log("No accounts."); return; }
            console.log("ID".padEnd(6) + "NICKNAME".padEnd(20) + "EMAIL".padEnd(30) + "PASSWORD".padEnd(10) + "LAST LOGIN");
            for (const r of rows) {
                console.log(String(r.userId).padEnd(6) + String(r.nickName ?? "-").padEnd(20) +
                            String(r.email ?? "-").padEnd(30) + (r.password ? "set" : "none").padEnd(10) +
                            fmtDate(r.loginTime));
            }
            console.log(`\nTotal: ${rows.length}. To reset: node accounts.js <userId> <newPassword>`);
            return;
        }

        const hash = await bcrypt.hash(newPassword, authConfig.saltRounds);
        const res = await conn.query("UPDATE account SET password = ? WHERE userId = ?", [hash, userId]);
        if (res.affectedRows === 0) {
            console.error(`Account ${userId} not found.`);
            process.exit(1);
        }
        console.log(`Done: password of account ${userId} is now "${newPassword}"`);
    } finally {
        await conn.end();
    }
})().catch((err) => {
    console.error("Error:", err.message);
    process.exit(1);
});