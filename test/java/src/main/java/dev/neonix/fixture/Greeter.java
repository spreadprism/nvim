package dev.neonix.fixture;

import java.util.Objects;

public record Greeter(String greeting) {
	public Greeter {
		Objects.requireNonNull(greeting, "greeting");
	}

	public String greet(String name) {
		if (name == null || name.isBlank()) {
			throw new IllegalArgumentException("name must not be blank");
		}
		return "%s, %s!".formatted(greeting, name.strip());
	}
}
