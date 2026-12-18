package dev.neonix.fixture;

public class App {
	public static void main(String[] args) {
		var greeter = new Greeter("Hello");
		var name = args.length > 0 ? args[0] : "world";
		System.out.println(greeter.greet(name));
    System.out.println(name);
	}
}
