DROP TABLE IF EXISTS dld_sales_raw;

CREATE TABLE dld_sales_raw (
    transaction_number   TEXT,
    instance_date        TEXT,
    group_en             TEXT,
    procedure_en         TEXT,
    is_offplan_en        TEXT,
    is_free_hold_en      TEXT,
    usage_en             TEXT,
    area_en              TEXT,
    prop_type_en         TEXT,
    prop_sb_type_en      TEXT,
    trans_value          TEXT,
    procedure_area       TEXT,
    actual_area          TEXT,
    rooms_en             TEXT,
    parking              TEXT,
    nearest_metro_en     TEXT,
    nearest_mall_en      TEXT,
    nearest_landmark_en  TEXT,
    total_buyer          TEXT,
    total_seller         TEXT,
    master_project_en    TEXT,
    project_en           TEXT
);

SELECT COUNT(*) FROM dld_sales_raw;