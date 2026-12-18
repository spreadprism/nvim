package dev.neonix.fixture;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class GreeterTest {
	private final Greeter greeter = new Greeter("Hello");

	@Test
	void shouldGreetByName() {
		assertEquals("Hello, Ada!", greeter.greet("Ada"));
	}

	@Test
	void shouldStripName() {
		assertEquals("Hello, Ada!", greeter.greet("  Ada "));
	}

	@ParameterizedTest
	@ValueSource(strings = { "", "   " })
	void shouldRejectBlankName(String name) {
		assertThrows(IllegalArgumentException.class, () -> greeter.greet(name));
	}
}
