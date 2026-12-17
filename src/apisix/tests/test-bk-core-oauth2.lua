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
local bk_core = require("apisix.plugins.bk-core.init")
local oauth2 = require("apisix.plugins.bk-core.oauth2")
local encode_base64url = require("ngx.base64").encode_base64url

describe(
    "bk-core.oauth2", function()
        local ctx

        before_each(
            function()
                ctx = {
                    var = {
                        bk_gateway_name = "demo",
                        uri = "/api/v1/users",
                    },
                }

                stub(
                    bk_core.config, "get_bk_apigateway_api_tmpl", function()
                        return "http://bkapi.example.com/api/{api_name}"
                    end
                )

                stub(
                    bk_core.config, "should_strip_subpath_prefix", function()
                        return false
                    end
                )
            end
        )

        after_each(
            function()
                bk_core.config.get_bk_apigateway_api_tmpl:revert()
                bk_core.config.should_strip_subpath_prefix:revert()
            end
        )

        context(
            "escape_auth_header_value", function()
                it(
                    "should return empty string for nil", function()
                        local result = oauth2._escape_auth_header_value(nil)
                        assert.is_equal("", result)
                    end
                )

                it(
                    "should return empty string for empty input", function()
                        local result = oauth2._escape_auth_header_value("")
                        assert.is_equal("", result)
                    end
                )

                it(
                    "should return value as-is when no special characters", function()
                        local result = oauth2._escape_auth_header_value("hello world")
                        assert.is_equal("hello world", result)
                    end
                )

                it(
                    "should escape double quotes", function()
                        local result = oauth2._escape_auth_header_value('say "hello"')
                        assert.is_equal('say \\"hello\\"', result)
                    end
                )

                it(
                    "should escape backslashes", function()
                        local result = oauth2._escape_auth_header_value("path\\to\\file")
                        assert.is_equal("path\\\\to\\\\file", result)
                    end
                )

                it(
                    "should escape both backslashes and double quotes", function()
                        local result = oauth2._escape_auth_header_value('a\\"b')
                        assert.is_equal('a\\\\\\"b', result)
                    end
                )
            end
        )

        context(
            "strip_subpath_prefix", function()
                it(
                    "should strip /api/{gateway_name} prefix from path", function()
                        local result = oauth2._strip_subpath_prefix("/api/demo/prod/api/v2/users", "demo")
                        assert.is_equal("/prod/api/v2/users", result)
                    end
                )

                it(
                    "should return / when path equals the prefix exactly", function()
                        local result = oauth2._strip_subpath_prefix("/api/demo", "demo")
                        assert.is_equal("/", result)
                    end
                )

                it(
                    "should not strip when path does not start with prefix", function()
                        local result = oauth2._strip_subpath_prefix("/prod/api/v2/users", "demo")
                        assert.is_equal("/prod/api/v2/users", result)
                    end
                )

                it(
                    "should not strip partial gateway name match", function()
                        local result = oauth2._strip_subpath_prefix("/api/demo-extra/prod", "demo")
                        assert.is_equal("/api/demo-extra/prod", result)
                    end
                )

                it(
                    "should handle path with only slash after prefix", function()
                        local result = oauth2._strip_subpath_prefix("/api/demo/", "demo")
                        assert.is_equal("/", result)
                    end
                )

                it(
                    "should handle gateway name with hyphens", function()
                        local result = oauth2._strip_subpath_prefix(
                            "/api/bk-apigateway/prod/api/v2/mcp-servers", "bk-apigateway"
                        )
                        assert.is_equal("/prod/api/v2/mcp-servers", result)
                    end
                )

                it(
                    "should return path unchanged when prefix is for different gateway", function()
                        local result = oauth2._strip_subpath_prefix("/api/other-gw/prod", "demo")
                        assert.is_equal("/api/other-gw/prod", result)
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - tmpl validation", function()
                it(
                    "should return a realm-only challenge when tmpl is nil", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return nil
                            end
                        )

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_equal(
                            'Bearer realm="bk-apigateway"',
                            header
                        )
                    end
                )

                it(
                    "should return a realm-only challenge when tmpl is empty", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return ""
                            end
                        )

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_equal(
                            'Bearer realm="bk-apigateway"',
                            header
                        )
                    end
                )

                it(
                    "should return a realm-only challenge for invalid tmpl format", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "not-a-valid-url"
                            end
                        )

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_equal(
                            'Bearer realm="bk-apigateway"',
                            header
                        )
                    end
                )

                it(
                    "should keep the caller's error when the tmpl has no host", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "https://"
                            end
                        )

                        local header = oauth2.build_www_authenticate_header(ctx, "invalid_token", "token expired")

                        assert.is_equal(
                            'Bearer realm="bk-apigateway", error="invalid_token", error_description="token expired"',
                            header
                        )
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - without error params", function()
                it(
                    "should handle subpath template format", function()
                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_not_nil(header)
                        assert.is_truthy(
                            string.find(
                                header,
                                'Bearer resource_metadata="http://bkapi.example.com/api/bk-apigateway/prod/',
                                1, true
                            )
                        )
                        -- Should NOT contain error= fields
                        assert.is_nil(string.find(header, 'error=', 1, true))
                    end
                )

                it(
                    "should handle subdomain template format", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "http://{api_name}.bkapi.example.com"
                            end
                        )

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_not_nil(header)
                        assert.is_truthy(
                            string.find(
                                header,
                                'resource_metadata="http://bk-apigateway.bkapi.example.com/prod/',
                                1, true
                            )
                        )
                    end
                )

                it(
                    "should use gateway_name in resource URL for subdomain template", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "http://{api_name}.bkapi.example.com"
                            end
                        )
                        ctx.var.bk_gateway_name = "my-gateway"

                        local header = oauth2.build_www_authenticate_header(ctx)

                        -- The resource URL origin should contain the gateway name
                        assert.is_truthy(
                            string.find(header, "my-gateway.bkapi.example.com", 1, true)
                        )
                    end
                )

                it(
                    "should URL-encode the resource path", function()
                        ctx.var.uri = "/api/v1/users?query=test&page=1"

                        local header = oauth2.build_www_authenticate_header(ctx)

                        -- The resource URL should be URL encoded
                        local expected = "resource=http%3A%2F%2Fbkapi.example.com%2Fapi%2Fv1%2Fusers"
                        assert.is_truthy(string.find(header, expected, 1, true))
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - with error params", function()
                it(
                    "should include error and error_description", function()
                        local header = oauth2.build_www_authenticate_header(
                            ctx, "invalid_token", "token has expired"
                        )

                        assert.is_truthy(
                            string.find(header, 'error="invalid_token"', 1, true)
                        )
                        assert.is_truthy(
                            string.find(header, 'error_description="token has expired"', 1, true)
                        )
                        -- Should also include resource_metadata
                        assert.is_truthy(
                            string.find(header, "resource_metadata=", 1, true)
                        )
                    end
                )

                it(
                    "should escape special characters in error_code", function()
                        local header = oauth2.build_www_authenticate_header(
                            ctx, 'invalid"token', "some error"
                        )

                        assert.is_truthy(
                            string.find(header, 'error="invalid\\"token"', 1, true)
                        )
                    end
                )

                it(
                    "should escape special characters in error_description", function()
                        local header = oauth2.build_www_authenticate_header(
                            ctx, "invalid_token", 'token "abc\\def" expired'
                        )

                        assert.is_truthy(
                            string.find(header, 'error_description="token \\"abc\\\\def\\" expired"', 1, true)
                        )
                    end
                )

                it(
                    "should not include error fields when only error_code is provided", function()
                        local header = oauth2.build_www_authenticate_header(ctx, "invalid_token", nil)

                        -- Should fall back to no-error path
                        assert.is_nil(string.find(header, 'error=', 1, true))
                    end
                )

                it(
                    "should not include error fields when only error_description is provided", function()
                        local header = oauth2.build_www_authenticate_header(ctx, nil, "some description")

                        -- Should fall back to no-error path
                        assert.is_nil(string.find(header, 'error=', 1, true))
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - defensive nil handling", function()
                it(
                    "should handle nil ctx gracefully", function()
                        local header = oauth2.build_www_authenticate_header(nil)

                        assert.is_not_nil(header)
                        -- Should use "unknown" as gateway name and "/" as path
                        assert.is_truthy(
                            string.find(header, "resource_metadata=", 1, true)
                        )
                    end
                )

                it(
                    "should handle nil ctx.var gracefully", function()
                        local header = oauth2.build_www_authenticate_header({ var = nil })

                        assert.is_not_nil(header)
                        assert.is_truthy(
                            string.find(header, "resource_metadata=", 1, true)
                        )
                    end
                )

                it(
                    "should default gateway_name to unknown when missing", function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "http://{api_name}.bkapi.example.com"
                            end
                        )
                        ctx.var.bk_gateway_name = nil

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_not_nil(header)
                        -- Should use "unknown" as the gateway name in subdomain
                        assert.is_truthy(
                            string.find(header, "unknown.bkapi.example.com", 1, true)
                        )
                    end
                )

                it(
                    "should default uri to / when missing", function()
                        ctx.var.uri = nil

                        local header = oauth2.build_www_authenticate_header(ctx)

                        assert.is_not_nil(header)
                        -- The resource URL should end with just the origin + "/"
                        assert.is_truthy(
                            string.find(header, "resource_metadata=", 1, true)
                        )
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - site path prefix", function()
                before_each(
                    function()
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "https://paas.example.com/bkapi/api/{api_name}"
                            end
                        )
                    end
                )

                it(
                    "restores the site prefix removed by ingress from the MCP resource URL", function()
                        ctx.var.bk_gateway_name = "bk-apigateway"
                        ctx.var.uri = "/api/bk-apigateway/prod/api/v2/mcp-servers/demo/mcp/"

                        local header = oauth2.build_www_authenticate_header(ctx, "invalid_request", "missing token")
                        local metadata = "https://paas.example.com/bkapi/api/bk-apigateway/prod/api/v2/open/"
                            .. ".well-known/oauth-protected-resource"
                        local resource = "https://paas.example.com/bkapi" .. ctx.var.uri
                        assert.is_equal(
                            metadata .. "?resource=" .. ngx.escape_uri(resource),
                            header:match('resource_metadata="([^"]+)"')
                        )
                    end
                )

                it(
                    "keeps a site prefix already present in the URI", function()
                        ctx.var.uri = "/bkapi/api/demo/prod/users"
                        local header = oauth2.build_www_authenticate_header(ctx)
                        assert.is_equal(
                            "https://paas.example.com/bkapi/api/demo/prod/users",
                            ngx.unescape_uri(header:match('resource=([^"]+)'))
                        )
                    end
                )

                it(
                    "does not restore the prefix for a partial gateway name match", function()
                        ctx.var.uri = "/api/demo-extra/prod/users"
                        local header = oauth2.build_www_authenticate_header(ctx)
                        assert.is_equal(
                            "https://paas.example.com/api/demo-extra/prod/users",
                            ngx.unescape_uri(header:match('resource=([^"]+)'))
                        )
                    end
                )
            end
        )

        context(
            "build_www_authenticate_header - subpath prefix stripping", function()
                it(
                    "should strip /api/{gateway_name} from path when enabled", function()
                        bk_core.config.should_strip_subpath_prefix:revert()
                        stub(
                            bk_core.config, "should_strip_subpath_prefix", function()
                                return true
                            end
                        )
                        bk_core.config.get_bk_apigateway_api_tmpl:revert()
                        stub(
                            bk_core.config, "get_bk_apigateway_api_tmpl", function()
                                return "http://{api_name}.bkapi.example.com"
                            end
                        )
                        ctx.var.bk_gateway_name = "bk-apigateway"
                        ctx.var.uri = "/api/bk-apigateway/prod/api/v2/mcp-servers"

                        local header = oauth2.build_www_authenticate_header(ctx)

                        -- The resource URL should NOT contain /api/bk-apigateway prefix
                        assert.is_truthy(
                            string.find(
                                header,
                                "bk-apigateway.bkapi.example.com%2Fprod%2Fapi%2Fv2%2Fmcp-servers",
                                1, true
                            )
                        )
                    end
                )

                it(
                    "should not strip when config is disabled", function()
                        ctx.var.bk_gateway_name = "demo"
                        ctx.var.uri = "/api/demo/prod/api/v2/users"

                        local header = oauth2.build_www_authenticate_header(ctx)

                        -- The resource URL should still contain /api/demo
                        assert.is_truthy(
                            string.find(
                                header,
                                "%2Fapi%2Fdemo%2Fprod%2Fapi%2Fv2%2Fusers",
                                1, true
                            )
                        )
                    end
                )

                it(
                    "should not strip when path does not match gateway prefix", function()
                        bk_core.config.should_strip_subpath_prefix:revert()
                        stub(
                            bk_core.config, "should_strip_subpath_prefix", function()
                                return true
                            end
                        )
                        ctx.var.bk_gateway_name = "demo"
                        ctx.var.uri = "/other/path/prod"

                        local header = oauth2.build_www_authenticate_header(ctx)

                        -- Path should remain unchanged
                        assert.is_truthy(
                            string.find(
                                header,
                                "%2Fother%2Fpath%2Fprod",
                                1, true
                            )
                        )
                    end
                )
            end
        )

        context(
            "is_real_app_code", function()
                it(
                    "should accept real app codes", function()
                        assert.is_true(oauth2.is_real_app_code("my-app"))
                    end
                )

                it(
                    "should reject builtin clients and empty values", function()
                        assert.is_false(oauth2.is_real_app_code("public"))
                        assert.is_false(oauth2.is_real_app_code("personal"))
                        assert.is_false(oauth2.is_real_app_code(""))
                        assert.is_false(oauth2.is_real_app_code(nil))
                    end
                )
            end
        )

        context(
            "Bearer prefix rules", function()
                local rules

                local function matches(token)
                    local validated_rules = oauth2.validate_bkauth_bearer_token_rules()
                    return oauth2.is_bkauth_bearer_token(token, validated_rules)
                end

                before_each(
                    function()
                        rules = {
                            { prefix_pattern = "^bk[oprs]_" },
                            { prefix_pattern = "^tai_pat_" },
                        }
                        stub(
                            bk_core.config, "get_oauth2_bearer_token_rules", function()
                                return rules
                            end
                        )
                    end
                )

                after_each(
                    function()
                        bk_core.config.get_oauth2_bearer_token_rules:revert()
                    end
                )

                it(
                    "should match known prefixes regardless of the suffix", function()
                        for _, token in ipairs({ "bko_", "bkp_short", "bkr_123", "bks_-", "tai_pat_any.thing-123" }) do
                            assert.is_true(matches(token))
                        end
                    end
                )

                it(
                    "should not match similar but different prefixes", function()
                        for _, token in ipairs({ "bkx_abc", "bk_abc", "tai_abc", "xbkp_abc" }) do
                            assert.is_false(matches(token))
                        end
                    end
                )

                it(
                    "should log a non-list configuration and match no tokens", function()
                        for _, value in ipairs({ true, false, "^bkp_", 1, { a = 1 } }) do
                            rules = value
                            local validated_rules, problems = oauth2.validate_bkauth_bearer_token_rules()
                            assert.same({}, validated_rules)
                            assert.same({ "bearer_token_rules must be a list" }, problems)
                            assert.is_false(oauth2.is_bkauth_bearer_token("bkp_abc", validated_rules))
                        end
                    end
                )

                it(
                    "should report and skip invalid rules while retaining valid prefixes", function()
                        rules = {
                            "invalid",
                            {},
                            { prefix_pattern = "^bk[" },
                            { prefix_pattern = "^tai_pat_" },
                        }
                        local validated_rules, problems = oauth2.validate_bkauth_bearer_token_rules()
                        assert.is_equal(3, #problems)
                        assert.matches("bearer_token_rules%[1%] must be an object", problems[1])
                        assert.matches("bearer_token_rules%[2%]%.prefix_pattern must be a string", problems[2])
                        assert.matches("bearer_token_rules%[3%]%.prefix_pattern=%^bk%[ is invalid", problems[3])
                        assert.is_false(oauth2.is_bkauth_bearer_token("bkp_abc", validated_rules))
                        assert.is_true(oauth2.is_bkauth_bearer_token("tai_pat_abc", validated_rules))
                    end
                )
            end
        )

        context(
            "Bearer JWT issuers", function()
                local allowed_issuer = "https://issuer.example.com/oauth2/"
                local other = "https://other.example/oauth2/"
                local header = encode_base64url('{"alg":"RS256"}')
                local signature = encode_base64url("signature")
                local issuer_config

                local function token_with_payload(payload)
                    return header .. "." .. encode_base64url(payload) .. "." .. signature
                end

                local function token_with_issuer(issuer)
                    return token_with_payload(core.json.encode({ iss = issuer }))
                end

                local function matches(token)
                    local issuers = oauth2.load_bkauth_jwt_issuer_config()
                    return oauth2.is_bkauth_bearer_token(token, { { prefix_pattern = "^bkp_" } }, issuers)
                end

                before_each(function()
                    issuer_config = { allowed_issuer, other }
                    stub(bk_core.config, "get_oauth2_jwt_issuers", function() return issuer_config end)
                end)

                after_each(function()
                    bk_core.config.get_oauth2_jwt_issuers:revert()
                end)

                it("matches configured issuers exactly and keeps opaque prefix matches", function()
                    assert.is_true(matches(token_with_issuer(allowed_issuer)))
                    assert.is_true(matches(token_with_issuer(other)))
                    assert.is_true(matches("bkp_short"))
                    assert.is_true(matches("bkp_" .. string.rep("a", 8192)))
                    assert.is_false(matches(token_with_issuer(allowed_issuer:upper())))
                    assert.is_false(matches(token_with_issuer(allowed_issuer:sub(1, -2))))
                    assert.is_false(matches(token_with_issuer("https://unlisted.example/")))
                end)

                it("disables JWT routing when the issuer list is absent, empty or invalid", function()
                    issuer_config = nil
                    assert.is_false(matches(token_with_issuer(allowed_issuer)))
                    issuer_config = {}
                    assert.is_false(matches(token_with_issuer(allowed_issuer)))
                    issuer_config = { [allowed_issuer] = true }
                    assert.is_false(matches(token_with_issuer(allowed_issuer)))
                    assert.is_true(matches("bkp_short"))
                end)

                it("reports invalid list entries and retains valid issuers", function()
                    issuer_config = { allowed_issuer, "", false }
                    local _, problems = oauth2.load_bkauth_jwt_issuer_config()
                    assert.equal(2, #problems)
                    assert.is_true(matches(token_with_issuer(allowed_issuer)))
                end)

                it("rejects malformed compact tokens and invalid or missing issuer claims", function()
                    local valid = token_with_issuer(allowed_issuer)
                    local payload = encode_base64url(core.json.encode({ iss = allowed_issuer }))
                    for _, token in ipairs({
                        valid .. ".extra", valid .. "=", valid .. "\n",
                        header .. "." .. payload, header .. "." .. payload .. ".",
                        "." .. payload .. "." .. signature, header .. ".." .. signature,
                        header .. "." .. payload .. ".bad+chars", "A." .. payload .. "." .. signature,
                        header .. ".A." .. signature, header .. "." .. payload .. ".A",
                        token_with_payload("not JSON"), token_with_payload('{"broken":'),
                        token_with_payload('null'), token_with_payload('[]'),
                        token_with_payload('{"nested":{"iss":"' .. allowed_issuer .. '"}}'),
                        token_with_payload('{"iss":null}'), token_with_payload('{"iss":42}'),
                    }) do
                        assert.is_false(matches(token))
                    end
                end)

                it("allows exactly 8192 bytes and rejects 8193 bytes", function()
                    for size = 8192, 8193 do
                        local payload = encode_base64url(core.json.encode({ iss = allowed_issuer }))
                        local prefix = header .. "." .. payload .. "."
                        if (size - #prefix) % 4 == 1 then
                            prefix = header .. "." ..
                                encode_base64url(core.json.encode({ iss = allowed_issuer }) .. " ") .. "."
                        end
                        local token = prefix .. string.rep("A", size - #prefix)
                        assert.equal(size, #token)
                        assert.equal(size == 8192, matches(token))
                    end
                end)
            end
        )
    end
)
