"""Writes schema/cloudkit.ckdb from the Core Data model in PourJudgment/Model/Models.swift,
matching what NSPersistentCloudKitContainer writes. SchemaTests checks the result.
Run: python3 tools/make_schema.py"""
import pathlib, re
root = pathlib.Path(__file__).resolve().parent.parent
src = (root / "PourJudgment/Model/Models.swift").read_text()
model = src[src.index("enum CoreDataModel"):]
TYPES = {"UUIDAttributeType": "STRING", "stringAttributeType": "STRING", "integer64AttributeType": "INT64",
         "booleanAttributeType": "INT64", "doubleAttributeType": "DOUBLE", "dateAttributeType": "TIMESTAMP",
         "binaryDataAttributeType": "BYTES"}
entities = {}
for m in re.finditer(r'let (\w+) = entity\("(\w+)", \w+\.self, \[(.*?)\n        \]\)', model, re.S):
    var, name, body = m.groups()
    fields = {}
    for a in re.finditer(r'attr\("(\w+)", \.(\w+)(.*?)\)', body):
        fname, t, rest = a.groups()
        fields["CD_" + fname] = TYPES[t]
        if "external: true" in rest:
            fields["CD_" + fname + "_ckAsset"] = "ASSET"
    fields["CD_entityName"] = "STRING"
    fields["CD_moveReceipt"] = "BYTES"
    entities[var] = (name, fields)
for r in re.finditer(r'relate\((\w+), "(\w+)", toMany: (\w+), [^,]+, (\w+), "(\w+)", toMany: (\w+),', model):
    a, aname, amany, b, bname, bmany = r.groups()
    if amany == "false": entities[a][1]["CD_" + aname] = "STRING"
    if bmany == "false": entities[b][1]["CD_" + bname] = "STRING"

SYS = '''        "___createTime" TIMESTAMP,
        "___createdBy"  REFERENCE,
        "___etag"       STRING,
        "___modTime"    TIMESTAMP,
        "___modifiedBy" REFERENCE,
        "___recordID"   REFERENCE QUERYABLE,'''
GRANTS = '''        GRANT WRITE TO "_creator",
        GRANT CREATE TO "_icloud",
        GRANT READ TO "_world"
    );'''
out = ["DEFINE SCHEMA", "", "    RECORD TYPE CDMR (", SYS, "        CD_entityNames STRING,", "        CD_movedAt TIMESTAMP,", GRANTS, ""]
for name, fields in sorted(entities.values()):
    out.append(f"    RECORD TYPE CD_{name} (")
    out.append(SYS)
    for f in sorted(fields):
        out.append(f"        {f} {fields[f]},")
    out.append(GRANTS)
    out.append("")
out += ['    RECORD TYPE "cloudkit.share" (', SYS, '        "cloudkit.thumbnailImageData" BYTES,', '        "cloudkit.title" STRING,',
        '        "cloudkit.type" STRING,', GRANTS, "",
        "    RECORD TYPE Users (", SYS.replace(" QUERYABLE", ""), "        roles LIST<INT64>,",
        '        GRANT WRITE TO "_creator",', '        GRANT READ TO "_world"', "    );"]
(root / "schema").mkdir(exist_ok=True)
(root / "schema/cloudkit.ckdb").write_text("\n".join(out) + "\n")
print(", ".join(sorted(n for n, _ in entities.values())))
