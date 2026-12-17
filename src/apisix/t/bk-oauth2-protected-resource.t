#
# TencentBlueKing is pleased to support the open source community by making
# 蓝鲸智云 - API 网关(BlueKing - APIGateway) available.
# Copyright (C) Tencent. All rights reserved.
# Licensed under the MIT License (the "License"); you may not use this file except
# in compliance with the License. You may obtain a copy of the License at
#
#     http://opensource.org/licenses/MIT
#
# Unless required by applicable law or agreed to in writing, software distributed under
# the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
# either express or implied. See the License for the specific language governing permissions and
# limitations under the License.
#
# We undertake not to change the open source license (MIT license) applicable
# to the current version of the project delivered to anyone in the future.
#

use t::APISIX 'no_plan';

repeat_each(1);
no_long_string();
no_root_location();
no_shuffle();

add_block_preprocessor(sub {
    my ($block) = @_;

    if (!defined $block->request) {
        $block->set_value("request", "GET /t");
    }
});

run_tests;

__DATA__

=== TEST 1: sanity - check_schema
--- config
    location /t {
        content_by_lua_block {
            local plugin = require("apisix.plugins.bk-oauth2-protected-resource")
            local ok, err = plugin.check_schema({})
            if not ok then
                ngx.say(err)
                return
            end

            ngx.say("done")
        }
    }
--- response_body
done

=== TEST 2: setup route with bk-oauth2-protected-resource plugin
--- config
    location /t {
        content_by_lua_block {
            local t = require("lib.test_admin").test
            local code, body = t('/apisix/admin/routes/1',
                ngx.HTTP_PUT,
                [[{
                    "plugins": {
                        "bk-oauth2-protected-resource": {}
                    },
                    "upstream": {
                        "nodes": {
                            "127.0.0.1:1980": 1
                        },
                        "type": "roundrobin"
                    },
                    "uri": "/hello"
                }]]
            )

            if code >= 300 then
                ngx.status = code
            end
            ngx.say(body)
        }
    }
--- response_body
passed

=== TEST 3: request with X-Bkapi-Authorization header should set is_bk_oauth2=false
--- request
GET /hello
--- more_headers
X-Bkapi-Authorization: {"bk_app_code": "test"}
--- response_body
hello world
--- no_error_log
[error]

=== TEST 4: request with Authorization Bearer header should set is_bk_oauth2=true
--- request
GET /hello
--- more_headers
Authorization: Bearer test-token-12345
--- response_body
hello world
--- no_error_log
[error]

=== TEST 5: request without auth headers should return 401 with WWW-Authenticate
--- request
GET /hello
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*

=== TEST 6: X-Bkapi-Authorization takes precedence over Authorization Bearer
--- request
GET /hello
--- more_headers
X-Bkapi-Authorization: {"bk_app_code": "test"}
Authorization: Bearer test-token
--- response_body
hello world
--- no_error_log
[error]

=== TEST 7: non-Bearer Authorization should return 401
--- request
GET /hello
--- more_headers
Authorization: Basic dXNlcjpwYXNz
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*

=== TEST 8: should strip /api/{gateway_name} prefix when enabled
--- config
    location /t {
        content_by_lua_block {
            local bk_core = require("apisix.plugins.bk-core.init")
            local oauth2 = require("apisix.plugins.bk-core.oauth2")
            local old_get_tmpl = bk_core.config.get_bk_apigateway_api_tmpl
            local old_should_strip = bk_core.config.should_strip_subpath_prefix

            bk_core.config.get_bk_apigateway_api_tmpl = function()
                return "http://{api_name}.bkapi.example.com"
            end
            bk_core.config.should_strip_subpath_prefix = function()
                return true
            end

            local header = oauth2.build_www_authenticate_header({
                var = {
                    bk_gateway_name = "bk-apigateway",
                    uri = "/api/bk-apigateway/prod/api/v2/mcp-servers/bk-apigateway-prod-debugger/mcp/",
                },
            }, "invalid_request", "no valid authentication header found")

            bk_core.config.get_bk_apigateway_api_tmpl = old_get_tmpl
            bk_core.config.should_strip_subpath_prefix = old_should_strip

            ngx.say(header)
        }
    }
--- request
GET /t
--- response_body_like
resource=http%3A%2F%2Fbk-apigateway.bkapi.example.com%2Fprod%2Fapi%2Fv2%2Fmcp-servers%2Fbk-apigateway-prod-debugger%2Fmcp%2F.*

=== TEST 9: should not strip prefix when disabled
--- config
    location /t {
        content_by_lua_block {
            local bk_core = require("apisix.plugins.bk-core.init")
            local oauth2 = require("apisix.plugins.bk-core.oauth2")
            local old_get_tmpl = bk_core.config.get_bk_apigateway_api_tmpl
            local old_should_strip = bk_core.config.should_strip_subpath_prefix

            bk_core.config.get_bk_apigateway_api_tmpl = function()
                return "http://{api_name}.bkapi.example.com"
            end
            bk_core.config.should_strip_subpath_prefix = function()
                return false
            end

            local header = oauth2.build_www_authenticate_header({
                var = {
                    bk_gateway_name = "bk-apigateway",
                    uri = "/api/bk-apigateway/prod/api/v2/mcp-servers/bk-apigateway-prod-debugger/mcp/",
                },
            }, "invalid_request", "no valid authentication header found")

            bk_core.config.get_bk_apigateway_api_tmpl = old_get_tmpl
            bk_core.config.should_strip_subpath_prefix = old_should_strip

            ngx.say(header)
        }
    }
--- request
GET /t
--- response_body_like
resource=http%3A%2F%2Fbk-apigateway.bkapi.example.com%2Fapi%2Fbk-apigateway%2Fprod%2Fapi%2Fv2%2Fmcp-servers%2Fbk-apigateway-prod-debugger%2Fmcp%2F.*

=== TEST 10: should not strip partial gateway name prefix
--- config
    location /t {
        content_by_lua_block {
            local bk_core = require("apisix.plugins.bk-core.init")
            local oauth2 = require("apisix.plugins.bk-core.oauth2")
            local old_get_tmpl = bk_core.config.get_bk_apigateway_api_tmpl
            local old_should_strip = bk_core.config.should_strip_subpath_prefix

            bk_core.config.get_bk_apigateway_api_tmpl = function()
                return "http://{api_name}.bkapi.example.com"
            end
            bk_core.config.should_strip_subpath_prefix = function()
                return true
            end

            local header = oauth2.build_www_authenticate_header({
                var = {
                    bk_gateway_name = "bk-apigateway",
                    uri = "/api/bk-apigateway-extra/prod/api/v2/mcp-servers",
                },
            }, "invalid_request", "no valid authentication header found")

            bk_core.config.get_bk_apigateway_api_tmpl = old_get_tmpl
            bk_core.config.should_strip_subpath_prefix = old_should_strip

            ngx.say(header)
        }
    }
--- request
GET /t
--- response_body_like
resource=http%3A%2F%2Fbk-apigateway.bkapi.example.com%2Fapi%2Fbk-apigateway-extra%2Fprod%2Fapi%2Fv2%2Fmcp-servers.*

=== TEST 11: configure cookie authentication entrypoint routes
--- config
    location /t {
        content_by_lua_block {
            local t = require("lib.test_admin").test
            local core = require("apisix.core")
            for _, cookie in ipairs({"bk_token", "bk_ticket"}) do
                local auth = cookie == "bk_token"
                    and {user_conf = {user_type = "bkuser", from_bk_token = true}}
                    or {rtx_conf = {user_type = "rtx", from_bk_ticket = true}}
                local code, body = t("/apisix/admin/routes/cookie-" .. cookie,
                    ngx.HTTP_PUT, core.json.encode({
                        uri = "/cookie-" .. cookie,
                        plugins = {
                            ["bk-stage-context"] = {
                                bk_gateway_name = "test", bk_stage_name = "prod",
                                jwt_private_key = "dGVzdA==", bk_api_auth = auth,
                            },
                            ["bk-resource-context"] = {
                                bk_resource_auth = {
                                    verified_user_required = true,
                                    verified_app_required = false,
                                },
                            },
                            ["bk-oauth2-protected-resource"] = {},
                            ["proxy-rewrite"] = {uri = "/hello"},
                            ["serverless-post-function"] = {
                                phase = "rewrite",
                                functions = {
                                    "return function(conf, ctx) ngx.header['X-Auth-Flow'] = ctx.var.is_bk_oauth2 and 'oauth2' or 'legacy' end"
                                },
                            },
                        },
                        upstream = {
                            nodes = {["127.0.0.1:1980"] = 1}, type = "roundrobin",
                        },
                    }))
                if code >= 300 then
                    ngx.status = code
                    ngx.say(body)
                    return
                end
            end
            ngx.say("passed")
        }
    }
--- response_body
passed

=== TEST 12: configured bk_token cookie selects legacy authentication
--- request
GET /cookie-bk_token
--- more_headers
Cookie: bk_token=user-ticket
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 13: configured bk_ticket cookie selects legacy authentication
--- request
GET /cookie-bk_ticket
--- more_headers
Cookie: bk_ticket=user-ticket
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 14: missing cookie retains OAuth2 challenge
--- request
GET /cookie-bk_token
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*

=== TEST 15: Bearer takes precedence over configured cookie
--- request
GET /cookie-bk_token
--- more_headers
Cookie: bk_token=user-ticket
Authorization: Bearer invalid-token
--- response_headers
X-Auth-Flow: oauth2
--- no_error_log
[error]

=== TEST 16: require app authentication on cookie entrypoint routes
--- config
    location /t {
        content_by_lua_block {
            local t = require("lib.test_admin").test
            local core = require("apisix.core")
            for _, cookie in ipairs({"bk_token", "bk_ticket"}) do
                local code, body = t("/apisix/admin/routes/cookie-" .. cookie,
                    ngx.HTTP_PATCH, core.json.encode({
                        plugins = {
                            ["bk-resource-context"] = {
                                bk_resource_auth = {
                                    verified_user_required = true,
                                    verified_app_required = true,
                                },
                            },
                        },
                    }))
                if code >= 300 then
                    ngx.status = code
                    ngx.say(body)
                    return
                end
            end
            ngx.say("passed")
        }
    }
--- response_body
passed

=== TEST 17: bk_token retains OAuth2 challenge when app authentication is required
--- extra_yaml_config
bk_gateway:
  hosts:
    bk-apigateway-api:
      tmpl: "http://{api_name}.bkapi.example.com"
--- request
GET /cookie-bk_token
--- more_headers
Cookie: bk_token=user-ticket
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*resource_metadata=.*

=== TEST 18: bk_ticket retains OAuth2 challenge when app authentication is required
--- extra_yaml_config
bk_gateway:
  hosts:
    bk-apigateway-api:
      tmpl: "http://{api_name}.bkapi.example.com"
--- request
GET /cookie-bk_ticket
--- more_headers
Cookie: bk_ticket=user-ticket
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*resource_metadata=.*

=== TEST 19: legacy app credentials in the query select legacy authentication without a user ticket
--- request
GET /cookie-bk_token?app_code=test-app&app_secret=test-secret
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 20: a query access_token selects legacy authentication
--- request
GET /cookie-bk_token?access_token=legacy-token
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 21: query bk_token selects legacy authentication on the bk_ticket cookie route
--- request
GET /cookie-bk_ticket?bk_token=user-ticket
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 22: query bk_ticket selects legacy authentication on the bk_token cookie route
--- request
GET /cookie-bk_token?bk_ticket=user-ticket
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 23: body-only credentials retain the OAuth2 challenge
--- request
POST /cookie-bk_token
{"access_token":"legacy-token"}
--- more_headers
Content-Type: application/json
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer .*

=== TEST 24: a query access_token key without a value selects legacy authentication
--- request
GET /cookie-bk_token?access_token
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 25: a query access_token key with an empty value selects legacy authentication
--- request
GET /cookie-bk_token?access_token=
--- response_headers
X-Auth-Flow: legacy
--- no_error_log
[error]

=== TEST 26: configure an MCP route after ingress has removed the site prefix
--- config
    location /t {
        content_by_lua_block {
            local t = require("lib.test_admin").test
            local code, body = t("/apisix/admin/routes/mcp-site",
                ngx.HTTP_PUT,
                [[{
                    "uri": "/api/bk-apigateway/prod/api/v2/mcp-servers/demo/mcp/",
                    "plugins": {
                        "bk-stage-context": {
                            "bk_gateway_name": "bk-apigateway",
                            "bk_stage_name": "prod",
                            "jwt_private_key": "dGVzdA==",
                            "bk_api_auth": {}
                        },
                        "bk-oauth2-protected-resource": {}
                    },
                    "upstream": {"nodes": {"127.0.0.1:1980": 1}, "type": "roundrobin"}
                }]])
            if code >= 300 then
                ngx.status = code
            end
            ngx.say(body)
        }
    }
--- response_body
passed

=== TEST 27: the 401 challenge restores the site prefix in the encoded resource URL
--- extra_yaml_config
bk_gateway:
  strip_subpath_prefix: false
  hosts:
    bk-apigateway-api:
      tmpl: "https://paas.example.com/bkapi/api/{api_name}"
--- request
POST /api/bk-apigateway/prod/api/v2/mcp-servers/demo/mcp/
--- error_code: 401
--- response_headers_like
WWW-Authenticate: Bearer resource_metadata="[^"]+[?]resource=https%3A%2F%2Fpaas[.]example[.]com%2Fbkapi%2Fapi%2Fbk-apigateway%2Fprod%2Fapi%2Fv2%2Fmcp-servers%2Fdemo%2Fmcp%2F".*
