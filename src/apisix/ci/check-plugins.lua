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

local decoder = require("luacheck.decoder")
local parser = require("luacheck.parser")
local lfs = require("lfs")

local directory = assert(arg[1], "usage: luajit check-plugins.lua <plugin-directory> [--priorities]")
local show_priorities = arg[2] == "--priorities"
local module_prefix = "apisix.plugins."
local existing_dependencies = {
    ["bk-jwt"] = {["bk-auth-verify.jwt-utils"] = true},
    ["bk-resource-header-rewrite"] = {["bk-stage-header-rewrite"] = true},
}
local priorities = {}
local failed = false

local function report(path, line, message)
    io.stderr:write(string.format("%s:%d: %s\n", path, line, message))
    failed = true
end

local function walk(node, visit)
    if type(node) ~= "table" then
        return
    end
    visit(node)
    for _, child in ipairs(node) do
        walk(child, visit)
    end
end

local function is_id(node, name)
    return node and node.tag == "Id" and node[1] == name
end

local function numeric_literal(node)
    if node and node.tag == "Number" then
        return tonumber(node[1])
    end
    if node and node.tag == "Op" and node[1] == "unm" and node[2].tag == "Number" then
        return -tonumber(node[2][1])
    end
end

local function required_module(node)
    if node.tag ~= "Call" then
        return
    end
    local argument
    if is_id(node[1], "require") then
        argument = node[2]
    elseif is_id(node[1], "pcall") and is_id(node[2], "require") then
        argument = node[3]
    end
    if argument and argument.tag == "String" and argument[1]:sub(1, #module_prefix) == module_prefix then
        return argument[1]:sub(#module_prefix + 1)
    end
end

local function check_plugin(path, owner, plugins)
    local file = assert(io.open(path))
    local ast = parser.parse(decoder.decode(file:read("*a")), {}, {})
    file:close()

    walk(ast, function(node)
        local dependency = required_module(node)
        local target = dependency and dependency:match("^[^.]+")
        if target and plugins[target] and target ~= owner
            and not (existing_dependencies[owner] and existing_dependencies[owner][dependency]) then
            report(path, node.line, "plugin imports " .. dependency .. "; use a shared helper")
        end
    end)

    if path ~= plugins[owner] then
        return
    end

    -- Plugin entrypoints export a local module table. Shared helpers can use other shapes.
    local returned = ast[#ast]
    local exported = returned and returned.tag == "Return" and returned[1]
    local fields = {}
    if exported and exported.tag == "Id" then
        for _, statement in ipairs(ast) do
            if statement.tag == "Local" or statement.tag == "Set" then
                for index, name in ipairs(statement[1]) do
                    local value = statement[2] and statement[2][index]
                    if is_id(name, exported[1]) and value and value.tag == "Table" then
                        for _, pair in ipairs(value) do
                            if pair.tag == "Pair" and pair[1].tag == "String" then
                                fields[pair[1][1]] = pair[2]
                            end
                        end
                    elseif name.tag == "Index" and is_id(name[1], exported[1])
                        and name[2].tag == "String" then
                        fields[name[2][1]] = value
                    end
                end
            end
        end
    end
    for _, field in ipairs({"schema", "check_schema"}) do
        if not fields[field] or fields[field].tag == "Nil" then
            report(path, 1, "plugin must export " .. field)
        end
    end
    local priority = numeric_literal(fields.priority)
    if not priority then
        report(path, 1, "plugin must declare a numeric priority")
    else
        priorities[#priorities + 1] = {name = owner, value = priority}
    end
end

local function check_helpers(path, owner, plugins)
    if lfs.symlinkattributes(path, "mode") ~= "directory" then
        return
    end
    for entry in lfs.dir(path) do
        local child = path .. "/" .. entry
        if entry:match("%.lua$") then
            check_plugin(child, owner, plugins)
        elseif entry:sub(1, 1) ~= "." then
            check_helpers(child, owner, plugins)
        end
    end
end

local plugins = {}
for entry in lfs.dir(directory) do
    local name = entry:match("^(bk%-[%l%d][%l%d%-]*)%.lua$")
    if name then
        plugins[name] = directory .. "/" .. entry
    elseif entry:match("^bk%-.*%.lua$") then
        report(directory .. "/" .. entry, 1, "use bk-<lowercase-hyphenated-name>.lua")
    end
end

for name, path in pairs(plugins) do
    check_plugin(path, name, plugins)
    check_helpers(directory .. "/" .. name, name, plugins)
end

if show_priorities and not failed then
    table.sort(priorities, function(a, b)
        if a.value == b.value then
            return a.name < b.name
        end
        return a.value > b.value
    end)
    for _, plugin in ipairs(priorities) do
        print(string.format("%6g  %s", plugin.value, plugin.name))
    end
end
os.exit(failed and 1 or 0)
