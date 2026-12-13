import os

print("hello")

os.chdir("test")


class PI:
    def __init__(self, v="1"):
        self.test: str = v


p = PI()
p2 = PI(2)

print(p.test)
print(p2)
