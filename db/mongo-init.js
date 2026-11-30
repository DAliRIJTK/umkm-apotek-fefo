// MongoDB 7 Schema Validators & FEFO Indexes for ObatSaku
// Executed automatically by docker-entrypoint-initdb.d on fresh volume init.

const dbName = process.env.MONGO_INITDB_DATABASE || "obatsaku";
const appDb = db.getSiblingDB(dbName);

appDb.createCollection("drugs", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "sku", "name", "category", "baseUnit", "packUnit", "unitsPerPack", "packsPerBox", "sellPriceBaseIdr", "sellPricePackIdr", "minStockBase"],
      properties: {
        _id: { bsonType: "string" },
        sku: { bsonType: "string" },
        name: { bsonType: "string" },
        genericName: { bsonType: "string" },
        category: { enum: ["OBAT_BEBAS", "OBAT_BEBAS_TERBATAS", "OBAT_KERAS", "ALKES_HERBAL"] },
        unitsPerPack: { bsonType: "int", minimum: 1 },
        packsPerBox: { bsonType: "int", minimum: 1 },
        sellPriceBaseIdr: { bsonType: "int", minimum: 1 },
        sellPricePackIdr: { bsonType: "int", minimum: 1 },
        minStockBase: { bsonType: "int", minimum: 0 }
      }
    }
  }
});
appDb.drugs.createIndex({ sku: 1 }, { unique: true });

appDb.createCollection("batches", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "drugId", "batchNo", "expiryDate", "receivedAt", "costPerBaseIdr", "initialQtyBase", "qtyRemainingBase", "status"],
      properties: {
        _id: { bsonType: "string" },
        drugId: { bsonType: "string" },
        batchNo: { bsonType: "string" },
        expiryDate: { bsonType: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$" },
        costPerBaseIdr: { bsonType: "int", minimum: 0 },
        initialQtyBase: { bsonType: "int", minimum: 1 },
        qtyRemainingBase: { bsonType: "int", minimum: 0 },
        status: { enum: ["ACTIVE", "DEPLETED", "DISPOSED"] }
      }
    }
  }
});
// Compound FEFO index for deterministic earliest-expiry batch lookup
appDb.batches.createIndex({ drugId: 1, status: 1, expiryDate: 1, receivedAt: 1 });

appDb.createCollection("patients", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "name", "phone", "allergyKeywords"],
      properties: {
        _id: { bsonType: "string" },
        name: { bsonType: "string" },
        phone: { bsonType: "string" },
        allergyKeywords: { bsonType: "array", items: { bsonType: "string" } }
      }
    }
  }
});

appDb.createCollection("cashier_shifts", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "shiftCode", "cashierName", "status", "openingCashIdr"],
      properties: {
        _id: { bsonType: "string" },
        shiftCode: { bsonType: "string" },
        status: { enum: ["OPEN", "CLOSED"] },
        openingCashIdr: { bsonType: "int", minimum: 0 }
      }
    }
  }
});
appDb.cashier_shifts.createIndex({ shiftCode: 1 }, { unique: true });

appDb.createCollection("sales", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "invoiceNo", "shiftId", "lines", "totalSellIdr", "totalCogsIdr", "grossMarginIdr", "paymentMethod", "paidIdr"],
      properties: {
        _id: { bsonType: "string" },
        invoiceNo: { bsonType: "string" },
        shiftId: { bsonType: "string" },
        totalSellIdr: { bsonType: "int", minimum: 1 },
        totalCogsIdr: { bsonType: "int", minimum: 0 },
        paymentMethod: { enum: ["TUNAI", "QRIS", "TRANSFER"] },
        paidIdr: { bsonType: "int", minimum: 1 }
      }
    }
  }
});
appDb.sales.createIndex({ invoiceNo: 1 }, { unique: true });
appDb.sales.createIndex({ shiftId: 1, createdAt: -1 });

appDb.createCollection("stock_mutations", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "seq", "actionType", "deltaQtyBase", "actorRole", "prevCrc32", "crc32"],
      properties: {
        seq: { bsonType: "int", minimum: 1 },
        actorRole: { enum: ["KASIR", "APOTEKER_ADMIN"] },
        prevCrc32: { bsonType: "string", pattern: "^[0-9A-F]{8}$" },
        crc32: { bsonType: "string", pattern: "^[0-9A-F]{8}$" }
      }
    }
  }
});
appDb.stock_mutations.createIndex({ seq: 1 }, { unique: true });

appDb.createCollection("sync_outbox");
appDb.sync_outbox.createIndex({ status: 1, queuedAt: 1 });
