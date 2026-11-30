// MongoDB 7 Schema Validators & FEFO Indexes for ObatSaku
// Executed automatically by docker-entrypoint-initdb.d on fresh volume init.

const dbName = process.env.MONGO_INITDB_DATABASE || "obatsaku";
const appDb = db.getSiblingDB(dbName);
const intOrLong = ["int", "long"];

appDb.createCollection("drugs", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: [
        "_id", "sku", "name", "genericName", "category",
        "baseUnit", "packUnit", "unitsPerPack", "packsPerBox",
        "sellPriceBaseIdr", "sellPricePackIdr", "minStockBase",
        "isActive", "updatedAt"
      ],
      properties: {
        _id: { bsonType: "string" },
        sku: { bsonType: "string" },
        name: { bsonType: "string" },
        genericName: { bsonType: "string" },
        category: { enum: ["OBAT_BEBAS", "OBAT_BEBAS_TERBATAS", "OBAT_KERAS", "ALKES_HERBAL"] },
        baseUnit: { bsonType: "string" },
        packUnit: { bsonType: "string" },
        unitsPerPack: { bsonType: intOrLong, minimum: 1 },
        packsPerBox: { bsonType: intOrLong, minimum: 1 },
        sellPriceBaseIdr: { bsonType: intOrLong, minimum: 1 },
        sellPricePackIdr: { bsonType: intOrLong, minimum: 1 },
        minStockBase: { bsonType: intOrLong, minimum: 0 },
        isActive: { bsonType: "bool" },
        updatedAt: { bsonType: "string" }
      }
    }
  }
});
appDb.drugs.createIndex({ sku: 1 }, { unique: true });

appDb.createCollection("batches", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: [
        "_id", "drugId", "batchNo", "supplierName", "expiryDate",
        "receivedAt", "costPerBaseIdr", "initialQtyBase",
        "qtyRemainingBase", "status"
      ],
      properties: {
        _id: { bsonType: "string" },
        drugId: { bsonType: "string" },
        batchNo: { bsonType: "string" },
        supplierName: { bsonType: "string" },
        expiryDate: { bsonType: "string", pattern: "^\\d{4}-\\d{2}-\\d{2}$" },
        receivedAt: { bsonType: "string" },
        costPerBaseIdr: { bsonType: intOrLong, minimum: 1 },
        initialQtyBase: { bsonType: intOrLong, minimum: 1 },
        qtyRemainingBase: { bsonType: intOrLong, minimum: 0 },
        status: { enum: ["ACTIVE", "DEPLETED", "DISPOSED"] }
      }
    }
  }
});
// Compound FEFO index & per-drug batch uniqueness
appDb.batches.createIndex({ drugId: 1, status: 1, expiryDate: 1, receivedAt: 1 });
appDb.batches.createIndex({ drugId: 1, batchNo: 1 }, { unique: true });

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
      required: [
        "_id", "shiftCode", "cashierName", "status", "openingCashIdr",
        "openedAt", "expectedCashIdr", "expectedQrisIdr", "expectedTransferIdr"
      ],
      properties: {
        _id: { bsonType: "string" },
        shiftCode: { bsonType: "string" },
        cashierName: { bsonType: "string" },
        status: { enum: ["OPEN", "CLOSED"] },
        openingCashIdr: { bsonType: intOrLong, minimum: 0 },
        openedAt: { bsonType: "string" },
        expectedCashIdr: { bsonType: intOrLong, minimum: 0 },
        expectedQrisIdr: { bsonType: intOrLong, minimum: 0 },
        expectedTransferIdr: { bsonType: intOrLong, minimum: 0 }
      }
    }
  }
});
appDb.cashier_shifts.createIndex({ shiftCode: 1 }, { unique: true });

appDb.createCollection("sales", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: [
        "_id", "invoiceNo", "shiftId", "cashierName", "lines",
        "totalSellIdr", "totalCogsIdr", "grossMarginIdr",
        "paymentMethod", "paidIdr", "changeIdr", "createdAt"
      ],
      properties: {
        _id: { bsonType: "string" },
        invoiceNo: { bsonType: "string" },
        shiftId: { bsonType: "string" },
        cashierName: { bsonType: "string" },
        lines: {
          bsonType: "array",
          minItems: 1,
          items: {
            bsonType: "object",
            required: ["drugId", "unitQty", "baseQtyDeducted", "lineSubtotalIdr", "allocations"]
          }
        },
        totalSellIdr: { bsonType: intOrLong, minimum: 1 },
        totalCogsIdr: { bsonType: intOrLong, minimum: 0 },
        grossMarginIdr: { bsonType: intOrLong },
        paymentMethod: { enum: ["TUNAI", "QRIS", "TRANSFER"] },
        paidIdr: { bsonType: intOrLong, minimum: 1 },
        changeIdr: { bsonType: intOrLong, minimum: 0 },
        createdAt: { bsonType: "string" }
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
      required: [
        "_id", "seq", "entryId", "actionType", "deltaQtyBase",
        "actorRole", "actorName", "referenceId", "note",
        "occurredAt", "prevCrc32", "crc32"
      ],
      properties: {
        _id: { bsonType: "string" },
        seq: { bsonType: intOrLong, minimum: 1 },
        entryId: { bsonType: "string" },
        actionType: {
          enum: [
            "RECEIVE_BATCH", "SALE_FEFO_DEDUCT", "OPNAME_ADJUST",
            "DISPOSE_EXPIRED", "CATALOG_UPSERT", "SHIFT_OPEN",
            "SHIFT_CLOSE", "AUTH_EVENT"
          ]
        },
        deltaQtyBase: { bsonType: intOrLong },
        actorRole: { enum: ["KASIR", "APOTEKER_ADMIN"] },
        actorName: { bsonType: "string" },
        referenceId: { bsonType: "string" },
        note: { bsonType: "string" },
        occurredAt: { bsonType: "string" },
        prevCrc32: { bsonType: "string", pattern: "^[0-9A-F]{8}$" },
        crc32: { bsonType: "string", pattern: "^[0-9A-F]{8}$" }
      }
    }
  }
});
appDb.stock_mutations.createIndex({ seq: 1 }, { unique: true });

appDb.createCollection("sync_outbox", {
  validator: {
    $jsonSchema: {
      bsonType: "object",
      required: ["_id", "collection", "documentId", "operation", "revision", "payload", "status", "queuedAt"],
      properties: {
        _id: { bsonType: "string" },
        collection: { bsonType: "string" },
        documentId: { bsonType: "string" },
        operation: { bsonType: "string" },
        revision: { bsonType: intOrLong, minimum: 1 },
        payload: { bsonType: "object" },
        status: { enum: ["PENDING", "SYNCED"] },
        queuedAt: { bsonType: "string" }
      }
    }
  }
});
appDb.sync_outbox.createIndex({ status: 1, queuedAt: 1 });
