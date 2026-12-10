import { Capacitor } from "@capacitor/core";
import { CapacitorSQLite, SQLiteConnection } from "@capacitor-community/sqlite";
import { migrations } from "./migrations.js";

const DATABASE_NAME = "wholesale_market";
const DATABASE_VERSION = 4;
const sqlite = new SQLiteConnection(CapacitorSQLite);
let databasePromise;

/**
 * ينشئ اتصال SQLite أصلياً ويطبق ترقيات المخطط بترتيبها.
 * لا يستخدم تخزين المتصفح أو IndexedDB كبديل لقاعدة البيانات.
 */
export function initializeDatabase() {
  if (!Capacitor.isNativePlatform()) {
    return Promise.reject(new Error("قاعدة البيانات مدعومة في نسخة Android الأصلية فقط."));
  }

  if (!databasePromise) {
    databasePromise = openAndMigrateDatabase().catch((error) => {
      databasePromise = undefined;
      throw error;
    });
  }

  return databasePromise;
}

async function openAndMigrateDatabase() {
  const consistency = await sqlite.checkConnectionsConsistency();
  const isConnected = await sqlite.isConnection(DATABASE_NAME, false);
  let db;

  if (consistency.result && isConnected.result) {
    db = await sqlite.retrieveConnection(DATABASE_NAME, false);
  } else {
    db = await sqlite.createConnection(
      DATABASE_NAME,
      false,
      "no-encryption",
      DATABASE_VERSION,
      false
    );
  }

  await db.open();
  await db.execute("PRAGMA foreign_keys = ON;");

  const currentVersion = await readSchemaVersion(db);
  for (const migration of migrations) {
    if (migration.version > currentVersion) {
      await db.execute("BEGIN IMMEDIATE;");
      try {
        await db.execute(migration.sql);
        await db.execute(`PRAGMA user_version = ${migration.version};`);
        await db.execute("COMMIT;");
      } catch (error) {
        await db.execute("ROLLBACK;");
        throw error;
      }
    }
  }

  return db;
}

async function readSchemaVersion(db) {
  const result = await db.query("PRAGMA user_version;");
  return Number(result.values?.[0]?.user_version ?? 0);
}
