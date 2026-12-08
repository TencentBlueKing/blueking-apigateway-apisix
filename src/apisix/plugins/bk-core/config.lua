--
-- TencentBlueKing is pleased to support the open source community by making
-- 蓝鲸智云 - API 网关(BlueKing - APIGateway) available.
-- Copyright (C) Tencent. All rights reserved.
-- Licensed under the MIT License (the "License"); you may not use this file except
-- in compliance with the License. You may obtain a copy of the License at
--
--     http://opensource.org/licenses/MIT
--
-- Unless required by applicable law or agreed to in writing, software distributed under
-- the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
-- either express or implied. See the License for the specific language governing permissions and
-- limitations under the License.
--
-- We undertake not to change the open source license (MIT license) applicable
-- to the current version of the project delivered to anyone in the future.
--

local core = require("apisix.core")

local next = next
local type = type
local string_lower = string.lower

local _M = {}

function _M.get_authorization_keys()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "bkauth", "authorization_keys")
end

---Get the sensitive keys
---@return table
function _M.get_sensitive_keys()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "bkauth", "sensitive_keys")
end

function _M.get_bkapp()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "bkapp")
end

function _M.get_instance_id()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "instance", "id")
end

function _M.get_instance_secret()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "instance", "secret")
end

function _M.get_iam_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "iam", "addr")
end

function _M.get_login_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "login", "addr")
end

function _M.get_login_token()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "login", "token")
end

function _M.get_login_tencent_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "login-tencent", "addr")
end

function _M.get_esb_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "esb", "addr")
end

function _M.get_authapi_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "authapi", "addr")
end

function _M.get_bkauth_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bkauth", "addr")
end

function _M.get_bkuser_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bkuser", "addr")
end

function _M.get_bkuser_token()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bkuser", "token")
end

function _M.get_bkauth_legacy_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bkauth-legacy", "addr")
end

function _M.get_ssm_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "ssm", "addr")
end


function _M.get_bk_apigateway_core_addr()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bk-apigateway-core-api", "addr")
end


function _M.get_bk_apigateway_api_tmpl()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "hosts", "bk-apigateway-api", "tmpl")
end


---Get the configured bkauth Bearer rules, with defaults for a missing or empty list.
function _M.get_oauth2_bearer_token_rules()
    local conf = core.config.local_conf()
    local rules = core.table.try_read_attr(conf, "bk_gateway", "bk_oauth2", "bearer_token_rules")
    if rules == nil or (type(rules) == "table" and next(rules) == nil) then
        return {
            { prefix_pattern = "^bk[oprs]_" },
            { prefix_pattern = "^tai_pat_" },
        }
    end
    return rules
end


function _M.get_oauth2_jwt_issuers()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "bk_oauth2", "jwt_issuers")
end


function _M.get_jwt_issuer()
    local conf = core.config.local_conf()
    return core.table.try_read_attr(conf, "bk_gateway", "jwt_issuer")
end

-- Currently unused by APISIX. Helm includes multi-tenant mode in use_login_v3_url.
function _M.get_enable_multi_tenant_mode()
    local conf = core.config.local_conf()

    local enable_multi_tenant_mode = core.table.try_read_attr(conf, "bk_gateway", "enable_multi_tenant_mode")
    if enable_multi_tenant_mode == nil then
        return false
    end
    return enable_multi_tenant_mode
end

function _M.get_use_login_v3_url()
    local conf = core.config.local_conf()

    local use_login_v3_url = core.table.try_read_attr(conf, "bk_gateway", "use_login_v3_url")
    if use_login_v3_url == nil then
        return false
    end
    return use_login_v3_url
end

function _M.should_strip_subpath_prefix()
    local conf = core.config.local_conf()
    local strip_subpath_prefix = core.table.try_read_attr(conf, "bk_gateway", "strip_subpath_prefix")
    if strip_subpath_prefix == nil then
        return false
    end

    if type(strip_subpath_prefix) == "boolean" then
        return strip_subpath_prefix
    end

    if type(strip_subpath_prefix) == "string" then
        return string_lower(strip_subpath_prefix) == "true"
    end

    return false
end

function _M.is_cache_disabled()
    local conf = core.config.local_conf()
    local cache_disabled = core.table.try_read_attr(conf, "bk_gateway", "cache", "disabled")
    return string_lower(cache_disabled or "false") == "true"
end

return _M
