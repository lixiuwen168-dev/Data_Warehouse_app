# =====================================
# JAVA 17 RUNTIME
# =====================================

FROM eclipse-temurin:17-jre

# Working directory
WORKDIR /app

# Copy Spring Boot JAR
COPY build/libs/app.jar app.jar

# Application port
EXPOSE 8081

# Start application
ENTRYPOINT ["java", "-jar", "app.jar"]
