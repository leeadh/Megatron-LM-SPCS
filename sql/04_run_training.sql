-- ============================================================
-- Megatron-LM SPCS: Run Pre-Training Job
-- ============================================================
-- Launch Megatron-LM GPT pre-training on GPU compute pool.
--
-- Demo mode: training_spec.yaml (1x A10G, GPT-2 Small 117M)
-- Production: training_spec_a100.yaml (8x A100, GPT-2 XL 1.5B)
-- ============================================================

USE ROLE ACCOUNTADMIN;
USE DATABASE MEGATRON_DB;
USE SCHEMA TRAINING;

-- Demo: GPT-2 Small on 1x A10G
EXECUTE JOB SERVICE
  IN COMPUTE POOL MEGATRON_GPU_POOL
  NAME = MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB
  FROM @SPECS_STAGE
  SPECIFICATION_FILE = 'training_spec.yaml'
  EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);

-- Production: GPT-2 XL on 8x A100 (uncomment when GPU_NV_L pool is ready)
-- EXECUTE JOB SERVICE
--   IN COMPUTE POOL MEGATRON_GPU_POOL_PROD
--   NAME = MEGATRON_DB.TRAINING.MEGATRON_TRAIN_JOB_PROD
--   FROM @SPECS_STAGE
--   SPECIFICATION_FILE = 'training_spec_a100.yaml'
--   EXTERNAL_ACCESS_INTEGRATIONS = (MEGATRON_EAI);
