package task.tracker.web;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Добавляет во все ответы /api/** заголовок {@code X-App-Version} с версией
 * приложения (проперти {@code app.version}, переопределяется env {@code APP_VERSION}).
 *
 * <p>Так клиент видит, какая версия сервиса ответила на запрос — основа
 * демонстрации стратегий деплоя (rolling / blue-green / canary / a-b / shadow).
 */
@Component
public class AppVersionHeaderFilter extends OncePerRequestFilter {

    public static final String HEADER = "X-App-Version";

    private final String appVersion;

    public AppVersionHeaderFilter(@Value("${app.version:1.0.0}") String appVersion) {
        this.appVersion = appVersion;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !request.getRequestURI().startsWith("/api/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        response.setHeader(HEADER, appVersion);
        chain.doFilter(request, response);
    }
}
