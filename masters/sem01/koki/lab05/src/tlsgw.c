#include <openssl/ssl.h>
#include <openssl/err.h>
#include <arpa/inet.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <unistd.h>

static FILE *keylogFile;

// openssl calls this func whenever a new tls secret is generated
static void keylogCallback(const SSL *ssl, const char *line){
	(void)ssl;

	if (fprintf(keylogFile, "%s\n", line) < 0 || fflush(keylogFile) == EOF){
		perror("Failed to write TLS key log");
	}
}

static void enableKeylog(SSL_CTX *ctx){
	const char *filePath = getenv("SSLKEYLOGFILE");
	if (filePath == NULL || *filePath == '\0') {
		return;
	}

	int fd = open(filePath, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_NONBLOCK, 0600);
	if (fd < 0) {
		perror("failed to open tls key log");
		exit(1);
	}

	struct stat fileInfo;
	if (fstat(fd, &fileInfo) < 0 || !S_ISREG(fileInfo.st_mode) || fileInfo.st_nlink != 1) {
		fprintf(stderr, "invalid tls key log file\n");
		close(fd);
		exit(1);
	}

	if (fchmod(fd, 0600) < 0 ) {
		perror("failed to set key log perms");
		close(fd);
		exit(1);
	}

	keylogFile = fdopen(fd, "a");
	if (keylogFile == NULL) {
		perror("fdopen");
		close(fd);
		exit(1);
	}

	SSL_CTX_set_keylog_callback(ctx, keylogCallback);
}

static int tcpListen(int port) {
	int serverFd = socket(AF_INET, SOCK_STREAM, 0);
	if (serverFd < 0){
		perror("socket");
		exit(1);
	}

	int opt = 1;
	setsockopt(serverFd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt));
	
	struct sockaddr_in addr = {0};
	
	addr.sin_family = AF_INET;
	addr.sin_port = htons(port);
	inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);

	if (bind(serverFd, (struct sockaddr*)&addr, sizeof(addr)) < 0) {
		perror("bind");
		exit(1);
	}

	if (listen(serverFd, 1) < 0) {
		perror("listen");
		exit(1);
	}
	 
	return serverFd;
}

static int tcpConnect(int port) {
	int fd = socket(AF_INET, SOCK_STREAM, 0);
	if (fd < 0){
		perror("socket");
		exit(1);
	}

	struct sockaddr_in addr = {0};
	addr.sin_family = AF_INET;
	addr.sin_port = htons(port);
	inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
	
	if (connect(fd, (struct sockaddr*)&addr, sizeof(addr)) < 0) {
		perror("connect");
		exit(1);
	}

	return fd;
}


static void relay(int plainFd, SSL *ssl) {
	int tlsFd = SSL_get_fd(ssl);
	unsigned char buf[4096];

	while (1) {
		fd_set readFds; 
		FD_ZERO(&readFds);
		FD_SET(plainFd, &readFds);
		FD_SET(tlsFd, &readFds);

		int maxFd = plainFd > tlsFd ? plainFd : tlsFd;

		if (select(maxFd + 1, &readFds, NULL, NULL, NULL) < 0) {
			break;
		}

		if (FD_ISSET(plainFd, &readFds)) {
			int n = read(plainFd, buf, sizeof(buf));

			if (n == 0) {
				int result = SSL_shutdown(ssl);

				if (result == 0) {
					result = SSL_shutdown(ssl);
				}

				if (result < 0) {
					ERR_print_errors_fp(stderr);
				}

				break;
			}

			if (n < 0) {
				perror("read");
				break;
			}

			if (SSL_write(ssl, buf, n) <= 0) {
				break;
			}
		}

		if (FD_ISSET(tlsFd, &readFds)) {
			int n = SSL_read(ssl, buf, sizeof(buf));

			if (n <= 0) {
				int error = SSL_get_error(ssl, n);

				if (error == SSL_ERROR_ZERO_RETURN) {
					SSL_shutdown(ssl);
				} else {
					ERR_print_errors_fp(stderr);
				}

				break;
			}

			if (write(plainFd, buf, n) != n) {
				perror("write");
				break;
			}
		}

	}
}

int main(int argc, char **argv) {
	if (argc != 2) {
		fprintf(stderr, "usage: %s server|client\n", argv[0]);
		return 1;
	}

	SSL_CTX *ctx;

	if (strcmp(argv[1], "server") == 0) {
		ctx = SSL_CTX_new(TLS_server_method());
		if (ctx == NULL) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		SSL_CTX_set_min_proto_version(ctx, TLS1_2_VERSION);

		if (SSL_CTX_use_certificate_file(ctx, "server.crt", SSL_FILETYPE_PEM) != 1 ||
			SSL_CTX_use_PrivateKey_file(ctx, "server.key", SSL_FILETYPE_PEM) != 1 ||
			SSL_CTX_check_private_key(ctx) != 1) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		int listenFd = tcpListen(2502);
		fprintf(stderr, "[gw-server] TLS 2502 -> modbus 1502\n");

		int clientFd = accept(listenFd, NULL, NULL);
		if (clientFd < 0) {
			perror("accept");
			return 1;
		}

		SSL *ssl = SSL_new(ctx); SSL_set_fd(ssl, clientFd);
		if (ssl == NULL || SSL_set_fd(ssl, clientFd) != 1 || SSL_accept(ssl) != 1) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		fprintf(stderr, "[gw-server] %s %s\n", SSL_get_version(ssl), SSL_get_cipher(ssl));

		int modbusFd = tcpConnect(1502);
		relay(modbusFd, ssl);

		SSL_free(ssl);
		close(clientFd);
		close(modbusFd);
		close(listenFd);

	} else if (strcmp(argv[1], "client") == 0) {
		ctx = SSL_CTX_new(TLS_client_method());
		if (ctx == NULL) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		SSL_CTX_set_min_proto_version(ctx, TLS1_2_VERSION);

		// trust the self-signed cert
		if (SSL_CTX_load_verify_locations(ctx, "server.crt", NULL) != 1) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		SSL_CTX_set_verify(ctx, SSL_VERIFY_PEER, NULL);
		enableKeylog(ctx);

		int listenFd = tcpListen(1503);
		fprintf(stderr, "[gw-client] plain 1503 -> TLS 2502\n");

		int modbusFd = accept(listenFd, NULL, NULL);
		if (modbusFd < 0) {
			perror("accept");
			return 1;
		}

		int gatewayFd = tcpConnect(2502);
		SSL *ssl = SSL_new(ctx);
		if (ssl == NULL || SSL_set_fd(ssl, gatewayFd) != 1 ||
			SSL_set1_host(ssl, "modbus-plc") != 1 || SSL_connect(ssl) != 1) {
			ERR_print_errors_fp(stderr);
			return 1;
		}

		if (SSL_get_verify_result(ssl) != X509_V_OK) {
			fprintf(stderr, "Failed to verify server certificate\n");
			return 1;
		}

		fprintf(stderr, "[gw-client] %s %s, cert OK\n", SSL_get_version(ssl), SSL_get_cipher(ssl));
		relay(modbusFd, ssl);

		SSL_free(ssl);
		close(modbusFd);
		close(gatewayFd);
		close(listenFd);

	} else {
		fprintf(stderr, "Unknown gateway mode: %s\n", argv[1]);
		return 1;
	}

	SSL_CTX_free(ctx);

	if (keylogFile != NULL) {
		fclose(keylogFile);
	}

	return 0;
}
