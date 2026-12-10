local executor = require("database.core.executor")

describe("executor", function()
	describe("strip_noise", function()
		it("removes the mysql 8 password warning", function()
			local raw = table.concat({
				"mysql: [Warning] Using a password on the command line interface can be insecure.",
				"id\tname",
				"1\tAlice",
			}, "\n")

			assert.are.equal("id\tname\n1\tAlice", executor.strip_noise(raw))
		end)

		it("removes the mariadb warning", function()
			local raw = "mariadb: [Warning] Using a password on the command line interface can be insecure.\nid\tname"

			assert.are.equal("id\tname", executor.strip_noise(raw))
		end)

		it("removes the mysql 5.x warning", function()
			local raw = "Warning: Using a password on the command line interface can be insecure.\nid\tname"

			assert.are.equal("id\tname", executor.strip_noise(raw))
		end)

		it("leaves ordinary output untouched", function()
			local raw = " id | name\n----+------\n  1 | Alice"

			assert.are.equal(raw, executor.strip_noise(raw))
		end)

		it("keeps error output", function()
			local raw = table.concat({
				"mysql: [Warning] Using a password on the command line interface can be insecure.",
				"ERROR 1146 (42S02) at line 1: Table 'db.nope' doesn't exist",
			}, "\n")

			assert.are.equal("ERROR 1146 (42S02) at line 1: Table 'db.nope' doesn't exist", executor.strip_noise(raw))
		end)

		it("does not strip a value that merely mentions a warning", function()
			local raw = "id\tmessage\n1\tthis mysql: [Warning] came from a column"

			assert.are.equal(raw, executor.strip_noise(raw))
		end)

		it("removes mariadb 11's deprecated program name notice", function()
			local raw = table.concat({
				"/nix/store/abc/bin/mysql: Deprecated program name. It will be removed in a future release, use "
					.. "'/nix/store/abc/bin/mariadb' instead",
				"ERROR 2002 (HY000): Can't connect to server on '127.0.0.1' (115)",
			}, "\n")

			assert.are.equal("ERROR 2002 (HY000): Can't connect to server on '127.0.0.1' (115)", executor.strip_noise(raw))
		end)

		it("handles empty and nil input", function()
			assert.are.equal("", executor.strip_noise(""))
			assert.are.equal("", executor.strip_noise(nil))
		end)
	end)

	describe("is_error", function()
		it("recognises a server-side error from each client", function()
			assert.is_true(executor.is_error('ERROR:  relation "nope" does not exist'))
			assert.is_true(executor.is_error("ERROR 1146 (42S02) at line 1: Table 'db.nope' doesn't exist"))
			assert.is_true(executor.is_error("Error: no such table: nope"))
		end)

		it("recognises a client that never reached the server", function()
			local raw = table.concat({
				'psql: error: connection to server at "127.0.0.1", port 5432 failed: Connection refused',
				"\tIs the server running on that host and accepting TCP/IP connections?",
			}, "\n")

			assert.is_true(executor.is_error(raw))
		end)

		it("leaves a result set alone", function()
			assert.is_false(executor.is_error(" id | name\n----+------\n  1 | Alice"))
			assert.is_false(executor.is_error(""))
			assert.is_false(executor.is_error(nil))
		end)
	end)
end)
