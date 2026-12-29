import os
import sys

def ensure_img_extension(filename):
    """Ensure filename has .img extension"""
    base, ext = os.path.splitext(filename)
    if ext.lower() != '.img':
        return base + '.img'
    return filename

def evaluate_size_expression(expr):
    """Safely evaluate size expression like '256*1024*1024'"""
    try:
        allowed_chars = set('0123456789+-*/(). ')
        if not all(c in allowed_chars for c in expr):
            raise ValueError("Invalid characters in size expression")
        result = eval(expr, {"__builtins__": {}}, {})
        if not isinstance(result, (int, float)):
            raise ValueError("Expression must evaluate to a number")
        return int(result)
    except Exception as e:
        raise ValueError(f"Invalid size expression: {e}")

if len(sys.argv) != 3:
    print("Usage: python script.py <filename> <size_expression>")
    print("Example: python script.py disk 256*1024*1024")
    sys.exit(1)

target_file = sys.argv[1]
size_expr = sys.argv[2]

# Ensure .img extension
target_file = ensure_img_extension(target_file)

# Evaluate size expression
try:
    file_size = evaluate_size_expression(size_expr)
    if file_size < 0:
        raise ValueError("Size cannot be negative")
except ValueError as e:
    print(f"Error: {e}")
    sys.exit(1)

# Create the file with specified size
try:
    with open(target_file, "wb") as f:
        f.truncate(file_size)
    print(f".img file '{target_file}' created successfully with size {file_size} bytes")
except Exception as e:
    print(f"Error creating file: {e}")
    sys.exit(1)