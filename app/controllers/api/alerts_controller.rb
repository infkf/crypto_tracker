module Api
  class AlertsController < ApplicationController
    before_action :set_alert, only: [ :show, :update, :destroy ]

    # GET /api/alerts
    def index
      alerts = Alert.order(created_at: :desc).includes(:alert_triggers)

      render json: {
        alerts: alerts.map { |alert| alert_json(alert) }
      }
    end

    # GET /api/alerts/:id
    def show
      render json: { alert: alert_json(@alert) }
    end

    # POST /api/alerts
    def create
      alert = Alert.new(alert_params)

      if alert.save
        render json: { alert: alert_json(alert) }, status: :created
      else
        render json: { errors: alert.errors.full_messages }, status: :unprocessable_content
      end
    end

    # PATCH/PUT /api/alerts/:id
    def update
      if @alert.update(alert_params)
        render json: { alert: alert_json(@alert) }
      else
        render json: { errors: @alert.errors.full_messages }, status: :unprocessable_content
      end
    end

    # DELETE /api/alerts/:id
    def destroy
      @alert.destroy
      head :no_content
    end

    private

    def set_alert
      @alert = Alert.find(params[:id])
    rescue ActiveRecord::RecordNotFound
      render json: { error: "Alert not found" }, status: :not_found
    end

    def alert_params
      params.require(:alert).permit(:symbol, :threshold_price, :direction, :enabled)
    end

    def alert_json(alert)
      {
        id: alert.id,
        symbol: alert.symbol,
        threshold_price: alert.threshold_price.to_f,
        direction: alert.direction,
        enabled: alert.enabled,
        last_triggered_at: alert.last_triggered_at,
        last_price: alert.last_price&.to_f,
        trigger_count: alert.alert_triggers.count,
        recent_triggers: alert.alert_triggers.recent.limit(5).map { |t| trigger_json(t) },
        created_at: alert.created_at,
        updated_at: alert.updated_at
      }
    end

    def trigger_json(trigger)
      {
        id: trigger.id,
        triggered_at: trigger.triggered_at,
        price: trigger.price.to_f,
        notification_status: trigger.notification_status
      }
    end
  end
end
