-- ============================================================
-- Megatron-LM SPCS: Run Preprocessing Job
-- ============================================================
-- Tokenize raw JSONL text into Megatron binary format
-- (.bin + .idx files) using Megatron's preprocess_data.py
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE DATABASE MEGATRON_DB;
USE SCHEMA TRAINING;

EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  NAME = MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB
  FROM @SPECS_STAGE
  SPECIFICATION_FILE = 'preprocess_spec.yaml'
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);

-- Check job status
DESCRIBE SERVICE MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB;

-- View logs
SELECT SYSTEM$GET_SERVICE_LOGS(
  'MEGATRON_DB.TRAINING.MEGATRON_PREPROCESS_JOB', '0', 'megatron-preprocess', 50
);

-- Verify output files
LIST @PROCESSED_DATA_STAGE;
