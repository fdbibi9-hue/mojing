# T-54 common deny snippets
location ~ /\.(?!well-known/) { return 404; }
