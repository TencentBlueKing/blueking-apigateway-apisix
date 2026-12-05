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

local chain = {
    "bk-stage-context",
    "bk-resource-context",
    "bk-cors",
    "bk-request-body-limit",
    "bk-oauth2-protected-resource",
    "bk-access-token-source",
    "bk-oauth2-verify",
    "bk-auth-verify",
    "bk-oauth2-appcode-validate",
    "bk-oauth2-audience-validate",
    "bk-auth-validate",
}

describe("authentication plugin execution order", function()
    for index = 1, #chain - 1 do
        local earlier = chain[index]
        local later = chain[index + 1]

        it(earlier .. " runs before " .. later, function()
            local first = require("apisix.plugins." .. earlier)
            local second = require("apisix.plugins." .. later)

            assert.is_true(first.priority > second.priority)
        end)
    end
end)
