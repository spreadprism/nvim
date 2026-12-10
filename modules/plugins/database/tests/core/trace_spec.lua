local trace = require("database.core.trace")
local config = require("database.config")
local debug_view = require("database.debug")

describe("trace", function()
	before_each(function()
		config.setup({ connections = {} })
		trace.clear()
	end)

	describe("redact", function()
		it("masks the password in a url", function()
			assert.are.equal(
				"postgresql://me:***@localhost:5432/app",
				trace.redact("postgresql://me:secret@localhost:5432/app")
			)
		end)

		it("masks mysql's -p argument", function()
			assert.are.equal("mysql -ume -p*** -h localhost", trace.redact("mysql -ume -phunter2 -h localhost"))
		end)

		it("masks PGPASSWORD and --password", function()
			assert.are.equal("PGPASSWORD=*** psql --password=***", trace.redact("PGPASSWORD=s3cr3t psql --password=pw"))
		end)
	end)

	describe("recording", function()
		it("groups events per run, oldest first", function()
			local one = trace.next_run()
			trace.record(one, "spawn", "psql", "local")
			trace.record(one, "sent", "SELECT 1;")
			trace.record(one, "exit", "exit 0 in 3ms")

			local two = trace.next_run()
			trace.record(two, "spawn", "psql")

			local runs = trace.runs()
			assert.are.equal(2, #runs)
			assert.are.equal(3, #runs[1].entries)
			assert.are.equal("local", runs[1].conn)
			assert.are.equal("SELECT 1;", runs[1].entries[2].text)
		end)

		it("keeps only the tail once history is exceeded", function()
			config.setup({ connections = {}, debug = { history = 3 } })

			local run = trace.next_run()
			for index = 1, 10 do
				trace.record(run, "sent", "q" .. index)
			end

			local entries = trace.entries()
			assert.are.equal(3, #entries)
			assert.are.equal("q8", entries[1].text)
			assert.are.equal("q10", entries[3].text)
		end)

		it("records nothing when history is zero", function()
			config.setup({ connections = {}, debug = { history = 0 } })

			trace.record(trace.next_run(), "sent", "SELECT 1;")

			assert.are.equal(0, #trace.entries())
		end)

		it("redacts on the way in, so the buffer never holds a secret", function()
			trace.record(trace.next_run(), "spawn", "psql postgres://me:secret@host/db")

			assert.are.equal("psql postgres://me:***@host/db", trace.entries()[1].text)
		end)
	end)
end)

describe("debug dump", function()
	before_each(function()
		config.setup({ connections = {} })
		trace.clear()
	end)

	it("says so when nothing has run", function()
		local lines = debug_view.lines()

		assert.is_truthy(table.concat(lines, "\n"):match("No query has been executed yet"))
	end)

	it("marks each event with its direction", function()
		local run = trace.next_run()
		trace.record(run, "spawn", "psql app", "local")
		trace.record(run, "sent", "SELECT * FROM nope;")
		trace.record(run, "stderr", 'ERROR:  relation "nope" does not exist')
		trace.record(run, "exit", "exit 1 in 9ms")

		local dump = table.concat(debug_view.lines(), "\n")

		assert.is_truthy(dump:match("%$ psql app"))
		assert.is_truthy(dump:match("> SELECT %* FROM nope;"))
		assert.is_truthy(dump:match("! ERROR:"))
		assert.is_truthy(dump:match("x exit 1 in 9ms"))
		assert.is_truthy(dump:match("## #%d+ on local %[exit 1 in 9ms%]"))
	end)

	it("indents a multi-line payload under its own timestamp", function()
		local run = trace.next_run()
		trace.record(run, "received", "id | name\n 1 | Alice")

		local lines = debug_view.lines()
		local body = lines[#lines]

		assert.is_truthy(body:match("^%s+1 | Alice$"))
	end)

	it("shows only the most recent runs", function()
		for index = 1, 5 do
			trace.record(trace.next_run(), "sent", "query" .. index)
		end

		local dump = table.concat(debug_view.lines({ runs = 2 }), "\n")

		assert.is_nil(dump:match("query3"))
		assert.is_truthy(dump:match("query4"))
		assert.is_truthy(dump:match("query5"))
	end)
end)
