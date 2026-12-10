// database-engine holds the database connections of neovim's database
// workbench. It speaks one JSON message per line on stdin / stdout (see
// internal/rpc) and exits when stdin closes, that is when the editor is gone.
package main

import (
	"fmt"
	"os"

	"database-engine/internal/rpc"
	"database-engine/internal/session"

	_ "database-engine/internal/engines/mysql"
	_ "database-engine/internal/engines/postgres"
	_ "database-engine/internal/engines/sqlite"
)

func main() {
	if len(os.Args) > 1 && os.Args[1] == "--version" {
		fmt.Println("database-engine protocol", session.Version)
		return
	}
	server := rpc.NewServer(os.Stdout)
	manager := session.NewManager()
	manager.Register(server)
	err := server.Serve(os.Stdin)
	manager.CloseAll()
	if err != nil {
		fmt.Fprintln(os.Stderr, "database-engine:", err)
		os.Exit(1)
	}
}
